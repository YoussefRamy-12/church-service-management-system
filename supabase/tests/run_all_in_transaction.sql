BEGIN;

-- Apply both additive migrations inside this transaction. The final ROLLBACK
-- removes these function changes as well as every test membership/event row.
-- No fixture rows are created; the runner discovers existing actors/classes/students.

-- Migration: 20261219150000_import_link_existing.sql
-- Import/link existing global student identities (additive RPC version).
-- Static-reviewed against the schema at a0b86b2b2a92e102a78e35ff786e8e175085d942.
-- No table/column/index changes. Existing find_student_candidates and v2 RPC remain intact.

CREATE OR REPLACE FUNCTION public.find_student_candidates_v2(
  p_service_id uuid,
  p_name text,
  p_birth_date date,
  p_phone text
)
RETURNS TABLE (
  student_id uuid,
  display_name text,
  age integer,
  match_score numeric,
  name_similarity numeric,
  birth_date_matches boolean,
  phone_matches boolean,
  phone_last3 text,
  already_in_service boolean,
  exists_in_other_service boolean,
  match_strength text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_name text;
  v_phone text;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;

  v_name := private.normalize_ar_name(p_name);
  v_phone := private.normalize_phone(p_phone);
  IF v_name IS NULL OR pg_catalog.char_length(v_name) < 3 THEN
    RETURN;
  END IF;

  RETURN QUERY
  WITH candidate_rows AS (
    SELECT
      s.id AS candidate_id,
      s.name AS candidate_name,
      s.birth_date AS candidate_birth_date,
      private.normalize_phone(s.phone) AS candidate_phone,
      extensions.similarity(s.normalized_name, v_name)::numeric AS name_sim,
      (s.birth_date IS NOT NULL AND p_birth_date IS NOT NULL
        AND s.birth_date = p_birth_date) AS dob_match,
      (v_phone IS NOT NULL AND private.normalize_phone(s.phone) = v_phone) AS tel_match,
      EXISTS (
        SELECT 1 FROM public.service_students ss
        WHERE ss.student_id = s.id AND ss.service_id = p_service_id
          AND ss.status <> 'rejected'
      ) AS in_destination,
      EXISTS (
        SELECT 1 FROM public.service_students ss
        WHERE ss.student_id = s.id AND ss.service_id <> p_service_id
          AND ss.status <> 'rejected'
      ) AS in_another_service
    FROM public.students s
    WHERE s.normalized_name OPERATOR(extensions.%) v_name
  ), scored AS (
    SELECT c.*,
      pg_catalog.round((100.0 * (
        0.65 * c.name_sim
        + 0.20 * CASE WHEN c.dob_match THEN 1.0 ELSE 0.0 END
        + 0.15 * CASE WHEN c.tel_match THEN 1.0 ELSE 0.0 END
      ))::numeric, 1) AS score
    FROM candidate_rows c
  )
  SELECT
    s.candidate_id,
    s.candidate_name,
    CASE WHEN s.candidate_birth_date IS NULL THEN NULL
      ELSE pg_catalog.date_part('year',
        pg_catalog.age(CURRENT_DATE, s.candidate_birth_date))::integer
    END,
    s.score,
    pg_catalog.round(s.name_sim, 4),
    s.dob_match,
    s.tel_match,
    CASE WHEN s.candidate_phone IS NULL THEN NULL
      ELSE pg_catalog.right(s.candidate_phone, 3) END,
    s.in_destination,
    s.in_another_service,
    CASE
      WHEN s.score >= 80 AND (s.dob_match OR s.tel_match) THEN 'strong'
      WHEN s.score >= 60 THEN 'probable'
      ELSE 'weak'
    END
  FROM scored s
  ORDER BY s.score DESC, s.candidate_id
  LIMIT 10;
END;
$function$;

REVOKE ALL ON FUNCTION public.find_student_candidates_v2(uuid,text,date,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_student_candidates_v2(uuid,text,date,text)
  TO authenticated;

-- Preserve the existing cross-service trigger unchanged. Its current policy permits
-- cross-service membership insertion only for platform super-admins. Consequently
-- v3 performs an explicit preflight check and does not claim to elevate this policy.
CREATE OR REPLACE FUNCTION public.register_service_student_v3(
  p_service_id uuid,
  p_decision text,
  p_existing_student_id uuid,
  p_name text,
  p_birth_date date,
  p_phone text,
  p_photo_path text,
  p_school text,
  p_grade text,
  p_is_deacon boolean,
  p_enrollment_date timestamptz,
  p_status text,
  p_idempotency_key uuid,
  p_class_id uuid DEFAULT NULL,
  p_proposed_class_id uuid DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_import_run_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := (SELECT auth.uid());
  v_super boolean;
  v_overall boolean;
  v_class_access boolean;
  v_effective_status text;
  v_effective_class uuid;
  v_effective_proposed uuid;
  v_student uuid;
  v_membership uuid;
  v_review uuid;
  v_score numeric;
  v_birth_match boolean;
  v_phone_match boolean;
  v_fp text;
  v_event public.student_identity_link_events%ROWTYPE;
  v_candidates uuid[];
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'idempotency_key_required' USING ERRCODE = '22023';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('link_existing','create_new','send_for_review') THEN
    RAISE EXCEPTION 'invalid_identity_decision' USING ERRCODE = '22023';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('pending','active') THEN
    RAISE EXCEPTION 'invalid_initial_membership_status' USING ERRCODE = '22023';
  END IF;
  IF p_service_id IS NULL OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(pg_catalog.btrim(p_name),'') IS NULL OR p_birth_date IS NULL
     OR NULLIF(pg_catalog.btrim(p_grade),'') IS NULL OR p_enrollment_date IS NULL THEN
    RAISE EXCEPTION 'required_student_fields_missing' USING ERRCODE = '22023';
  END IF;
  IF p_class_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.classes c WHERE c.id=p_class_id AND c.service_id=p_service_id
  ) THEN
    RAISE EXCEPTION 'class_does_not_belong_to_service' USING ERRCODE = '23514';
  END IF;
  IF p_proposed_class_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.classes c WHERE c.id=p_proposed_class_id AND c.service_id=p_service_id
  ) THEN
    RAISE EXCEPTION 'proposed_class_does_not_belong_to_service' USING ERRCODE = '23514';
  END IF;

  v_super := (SELECT private.is_super_admin());
  v_overall := (SELECT private.is_overall_admin_for_service(p_service_id));
  v_class_access := p_class_id IS NOT NULL
    AND (SELECT private.can_access_class(p_class_id));

  -- Active assignment requires a privileged service role or access to the
  -- requested class. Otherwise the class is retained as a proposal only.
  IF v_super OR v_overall OR v_class_access THEN
    v_effective_status := 'active';
    v_effective_class := COALESCE(p_class_id, p_proposed_class_id);
    v_effective_proposed := NULL;
    IF v_effective_class IS NULL THEN
      RAISE EXCEPTION 'active_membership_requires_current_class' USING ERRCODE = '23514';
    END IF;
  ELSE
    v_effective_status := 'pending';
    v_effective_class := NULL;
    v_effective_proposed := COALESCE(p_proposed_class_id, p_class_id);
    IF v_effective_proposed IS NULL THEN
      RAISE EXCEPTION 'pending_membership_requires_proposed_class'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  v_fp := pg_catalog.md5(pg_catalog.jsonb_build_object(
    'service_id',p_service_id,'decision',p_decision,
    'existing_student_id',p_existing_student_id,
    'name',private.normalize_ar_name(p_name),'birth_date',p_birth_date,
    'phone',private.normalize_phone(p_phone),'photo_path',p_photo_path,
    'school',p_school,'grade',p_grade,'is_deacon',p_is_deacon,
    'enrollment_date',p_enrollment_date,'requested_status',p_status,
    'requested_class_id',p_class_id,'requested_proposed_class_id',p_proposed_class_id,
    'notes',p_notes,'import_run_id',p_import_run_id
  )::text);

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_actor::text || p_idempotency_key::text,0)
  );
  SELECT e.* INTO v_event FROM public.student_identity_link_events e
  WHERE e.decided_by=v_actor AND e.idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_event.request_fingerprint <> v_fp THEN
      RAISE EXCEPTION 'idempotency_key_reused_with_different_payload' USING ERRCODE='22023';
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'outcome', CASE v_event.action
        WHEN 'created_new' THEN 'created_new'
        WHEN 'linked_existing' THEN 'linked_existing'
        ELSE 'sent_for_review' END,
      'student_id',v_event.student_id,'membership_id',v_event.membership_id,
      'membership_status', (SELECT ss.status::text FROM public.service_students ss WHERE ss.id=v_event.membership_id),
      'effective_class_id', (SELECT ss.class_id FROM public.service_students ss WHERE ss.id=v_event.membership_id),
      'review_request_id',v_event.review_request_id
    );
  END IF;

  IF p_decision='send_for_review' THEN
    SELECT COALESCE(array_agg(c.student_id ORDER BY c.match_score DESC,c.student_id),ARRAY[]::uuid[])
    INTO v_candidates
    FROM public.find_student_candidates_v2(p_service_id,p_name,p_birth_date,p_phone) c;
    INSERT INTO public.student_identity_review_requests(
      service_id,requested_by,proposed_student_data,candidate_student_ids,
      idempotency_key,request_fingerprint
    ) VALUES (
      p_service_id,v_actor,
      pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
        'name',pg_catalog.btrim(p_name),'birth_date',p_birth_date,
        'phone',NULLIF(pg_catalog.btrim(COALESCE(p_phone,'')),''),
        'photo_path',NULLIF(pg_catalog.btrim(COALESCE(p_photo_path,'')),''),
        'school',NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),
        'grade',pg_catalog.btrim(p_grade),'is_deacon',COALESCE(p_is_deacon,false),
        'enrollment_date',p_enrollment_date,'status',v_effective_status,
        'class_id',v_effective_class,'proposed_class_id',v_effective_proposed
      )),v_candidates,p_idempotency_key,v_fp
    ) RETURNING id INTO v_review;
    INSERT INTO public.student_identity_link_events(
      service_id,action,decided_by,match_basis,request_fingerprint,idempotency_key,review_request_id
    ) VALUES (
      p_service_id,'sent_for_review',v_actor,
      pg_catalog.jsonb_build_object('candidate_count',pg_catalog.cardinality(v_candidates),
        'import_run_id',p_import_run_id,'sensitive_data_included',false),
      v_fp,p_idempotency_key,v_review
    );
    RETURN pg_catalog.jsonb_build_object(
      'outcome','sent_for_review','student_id',NULL,'membership_id',NULL,
      'membership_status','pending','effective_class_id',v_effective_proposed,
      'review_request_id',v_review
    );
  END IF;

  IF p_decision='link_existing' THEN
    IF p_existing_student_id IS NULL THEN
      RAISE EXCEPTION 'existing_student_id_required' USING ERRCODE='22023';
    END IF;
    SELECT c.match_score,c.birth_date_matches,c.phone_matches
    INTO v_score,v_birth_match,v_phone_match
    FROM public.find_student_candidates_v2(p_service_id,p_name,p_birth_date,p_phone) c
    WHERE c.student_id=p_existing_student_id;
    IF v_score IS NULL OR v_score < 60 THEN
      RAISE EXCEPTION 'candidate_no_longer_matches' USING ERRCODE='23514';
    END IF;
    IF EXISTS (SELECT 1 FROM public.service_students ss
      WHERE ss.student_id=p_existing_student_id AND ss.service_id=p_service_id) THEN
      RAISE EXCEPTION 'student_already_in_service' USING ERRCODE='23505';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.id = p_existing_student_id AND s.service_id = p_service_id
    ) AND NOT v_super THEN
      RAISE EXCEPTION 'cross_service_identity_link_requires_super_admin_under_existing_trigger'
        USING ERRCODE = '42501';
    END IF;
    v_student := p_existing_student_id;
  ELSE
    IF p_existing_student_id IS NOT NULL THEN
      RAISE EXCEPTION 'existing_student_id_not_allowed_for_create_new' USING ERRCODE='22023';
    END IF;
    v_student := pg_catalog.gen_random_uuid();
    BEGIN
      INSERT INTO public.students(
        id,service_id,current_class_id,proposed_class_id,name,birth_date,phone,
        school,grade,enrollment_at,approval_status,photo_path,notes,is_deacon
      ) VALUES (
        v_student,p_service_id,v_effective_class,v_effective_proposed,
        pg_catalog.btrim(p_name),p_birth_date,
        NULLIF(pg_catalog.btrim(COALESCE(p_phone,'')),''),
        COALESCE(NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),''),
        pg_catalog.btrim(p_grade),p_enrollment_date,
        CASE WHEN v_effective_status='active' THEN 'approved'::public.student_approval_status
             ELSE 'pending'::public.student_approval_status END,
        NULLIF(pg_catalog.btrim(COALESCE(p_photo_path,'')),''),
        NULLIF(pg_catalog.btrim(COALESCE(p_notes,'')),''),COALESCE(p_is_deacon,false)
      );
    EXCEPTION WHEN unique_violation THEN
      RAISE EXCEPTION 'possible_duplicate' USING ERRCODE='23505';
    END;
  END IF;

  v_membership := pg_catalog.gen_random_uuid();
  INSERT INTO public.service_students(
    id,student_id,service_id,class_id,proposed_class_id,enrollment_date,
    status,school,grade,is_deacon,notes
  ) VALUES (
    v_membership,v_student,p_service_id,v_effective_class,v_effective_proposed,
    p_enrollment_date,v_effective_status,
    NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),
    pg_catalog.btrim(p_grade),COALESCE(p_is_deacon,false),
    NULLIF(pg_catalog.btrim(COALESCE(p_notes,'')),'')
  );

  INSERT INTO public.student_identity_link_events(
    student_id,service_id,membership_id,action,decided_by,match_basis,
    request_fingerprint,idempotency_key
  ) VALUES (
    v_student,p_service_id,v_membership,
    CASE WHEN p_decision='link_existing' THEN 'linked_existing' ELSE 'created_new' END,
    v_actor,
    pg_catalog.jsonb_build_object(
      'server_reverified_candidate',p_decision='link_existing',
      'match_score',v_score,'birth_date_match',COALESCE(v_birth_match,false),
      'phone_match',COALESCE(v_phone_match,false),'import_run_id',p_import_run_id,
      'sensitive_data_included',false
    ),v_fp,p_idempotency_key
  );

  -- Sensitive-data rule: imports MUST NOT upsert student_sensitive_data when
  -- outcome = linked_existing. That global row belongs to the identity owner.
  RETURN pg_catalog.jsonb_build_object(
    'outcome',CASE WHEN p_decision='link_existing' THEN 'linked_existing' ELSE 'created_new' END,
    'student_id',v_student,'membership_id',v_membership,
    'membership_status',v_effective_status,'effective_class_id',v_effective_class,
    'review_request_id',NULL
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) TO authenticated;

COMMENT ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) IS 'Identity-safe service membership registration. Imports must not write student_sensitive_data for linked_existing outcomes; confidential data remains owned by the identity service.';


-- Migration: 20261220100000_verified_cross_service_link_rpc.sql
-- Cross-service membership inserts are allowed only when the call stack proves
-- that register_service_student_v3 is the actual invoking PL/pgSQL function.
-- The RPC itself performs auth, service, class, candidate and idempotency checks.
CREATE OR REPLACE FUNCTION private.enforce_verified_student_membership_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_identity_service_id uuid;
  v_call_stack text;
  v_verified_rpc boolean := false;
BEGIN
  SELECT s.service_id INTO v_identity_service_id
  FROM public.students s
  WHERE s.id = NEW.student_id;

  IF v_identity_service_id IS NULL THEN
    RAISE EXCEPTION 'global_student_identity_not_found'
      USING ERRCODE = '23503';
  END IF;

  IF v_identity_service_id <> NEW.service_id THEN
    GET DIAGNOSTICS v_call_stack = PG_CONTEXT;
    v_verified_rpc :=
      v_call_stack ~ 'PL/pgSQL function (public\.)?register_service_student_v3\(';

    IF NOT (SELECT private.is_super_admin())
       AND (
         NOT v_verified_rpc
         OR (SELECT auth.uid()) IS NULL
       ) THEN
      RAISE EXCEPTION 'cross_service_identity_link_requires_verified_workflow'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.enforce_verified_student_membership_link()
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.register_service_student_v3(
  p_service_id uuid,
  p_decision text,
  p_existing_student_id uuid,
  p_name text,
  p_birth_date date,
  p_phone text,
  p_photo_path text,
  p_school text,
  p_grade text,
  p_is_deacon boolean,
  p_enrollment_date timestamptz,
  p_status text,
  p_idempotency_key uuid,
  p_class_id uuid DEFAULT NULL,
  p_proposed_class_id uuid DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_import_run_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := (SELECT auth.uid());
  v_super boolean;
  v_overall boolean;
  v_class_access boolean;
  v_effective_status text;
  v_effective_class uuid;
  v_effective_proposed uuid;
  v_student uuid;
  v_membership uuid;
  v_review uuid;
  v_score numeric;
  v_birth_match boolean;
  v_phone_match boolean;
  v_fp text;
  v_event public.student_identity_link_events%ROWTYPE;
  v_candidates uuid[];
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'idempotency_key_required' USING ERRCODE = '22023';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('link_existing','create_new','send_for_review') THEN
    RAISE EXCEPTION 'invalid_identity_decision' USING ERRCODE = '22023';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('pending','active') THEN
    RAISE EXCEPTION 'invalid_initial_membership_status' USING ERRCODE = '22023';
  END IF;
  IF p_service_id IS NULL OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(pg_catalog.btrim(p_name),'') IS NULL OR p_birth_date IS NULL
     OR NULLIF(pg_catalog.btrim(p_grade),'') IS NULL OR p_enrollment_date IS NULL THEN
    RAISE EXCEPTION 'required_student_fields_missing' USING ERRCODE = '22023';
  END IF;
  IF p_class_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.classes c WHERE c.id=p_class_id AND c.service_id=p_service_id
  ) THEN
    RAISE EXCEPTION 'class_does_not_belong_to_service' USING ERRCODE = '23514';
  END IF;
  IF p_proposed_class_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.classes c WHERE c.id=p_proposed_class_id AND c.service_id=p_service_id
  ) THEN
    RAISE EXCEPTION 'proposed_class_does_not_belong_to_service' USING ERRCODE = '23514';
  END IF;

  v_super := (SELECT private.is_super_admin());
  v_overall := (SELECT private.is_overall_admin_for_service(p_service_id));
  v_class_access := p_class_id IS NOT NULL
    AND (SELECT private.can_access_class(p_class_id));

  -- Active assignment requires a privileged service role or access to the
  -- requested class. Otherwise the class is retained as a proposal only.
  IF v_super OR v_overall OR v_class_access THEN
    v_effective_status := 'active';
    v_effective_class := COALESCE(p_class_id, p_proposed_class_id);
    v_effective_proposed := NULL;
    IF v_effective_class IS NULL THEN
      RAISE EXCEPTION 'active_membership_requires_current_class' USING ERRCODE = '23514';
    END IF;
  ELSE
    v_effective_status := 'pending';
    v_effective_class := NULL;
    v_effective_proposed := COALESCE(p_proposed_class_id, p_class_id);
    IF v_effective_proposed IS NULL THEN
      RAISE EXCEPTION 'pending_membership_requires_proposed_class'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  v_fp := pg_catalog.md5(pg_catalog.jsonb_build_object(
    'service_id',p_service_id,'decision',p_decision,
    'existing_student_id',p_existing_student_id,
    'name',private.normalize_ar_name(p_name),'birth_date',p_birth_date,
    'phone',private.normalize_phone(p_phone),'photo_path',p_photo_path,
    'school',p_school,'grade',p_grade,'is_deacon',p_is_deacon,
    'enrollment_date',p_enrollment_date,'requested_status',p_status,
    'requested_class_id',p_class_id,'requested_proposed_class_id',p_proposed_class_id,
    'notes',p_notes,'import_run_id',p_import_run_id
  )::text);

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_actor::text || p_idempotency_key::text,0)
  );
  SELECT e.* INTO v_event FROM public.student_identity_link_events e
  WHERE e.decided_by=v_actor AND e.idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_event.request_fingerprint <> v_fp THEN
      RAISE EXCEPTION 'idempotency_key_reused_with_different_payload' USING ERRCODE='22023';
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'outcome', CASE v_event.action
        WHEN 'created_new' THEN 'created_new'
        WHEN 'linked_existing' THEN 'linked_existing'
        ELSE 'sent_for_review' END,
      'student_id',v_event.student_id,'membership_id',v_event.membership_id,
      'membership_status', (SELECT ss.status::text FROM public.service_students ss WHERE ss.id=v_event.membership_id),
      'effective_class_id', (SELECT ss.class_id FROM public.service_students ss WHERE ss.id=v_event.membership_id),
      'review_request_id',v_event.review_request_id
    );
  END IF;

  IF p_decision='send_for_review' THEN
    SELECT COALESCE(array_agg(c.student_id ORDER BY c.match_score DESC,c.student_id),ARRAY[]::uuid[])
    INTO v_candidates
    FROM public.find_student_candidates_v2(p_service_id,p_name,p_birth_date,p_phone) c;
    INSERT INTO public.student_identity_review_requests(
      service_id,requested_by,proposed_student_data,candidate_student_ids,
      idempotency_key,request_fingerprint
    ) VALUES (
      p_service_id,v_actor,
      pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
        'name',pg_catalog.btrim(p_name),'birth_date',p_birth_date,
        'phone',NULLIF(pg_catalog.btrim(COALESCE(p_phone,'')),''),
        'photo_path',NULLIF(pg_catalog.btrim(COALESCE(p_photo_path,'')),''),
        'school',NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),
        'grade',pg_catalog.btrim(p_grade),'is_deacon',COALESCE(p_is_deacon,false),
        'enrollment_date',p_enrollment_date,'status',v_effective_status,
        'class_id',v_effective_class,'proposed_class_id',v_effective_proposed
      )),v_candidates,p_idempotency_key,v_fp
    ) RETURNING id INTO v_review;
    INSERT INTO public.student_identity_link_events(
      service_id,action,decided_by,match_basis,request_fingerprint,idempotency_key,review_request_id
    ) VALUES (
      p_service_id,'sent_for_review',v_actor,
      pg_catalog.jsonb_build_object('candidate_count',pg_catalog.cardinality(v_candidates),
        'import_run_id',p_import_run_id,'sensitive_data_included',false),
      v_fp,p_idempotency_key,v_review
    );
    RETURN pg_catalog.jsonb_build_object(
      'outcome','sent_for_review','student_id',NULL,'membership_id',NULL,
      'membership_status','pending','effective_class_id',v_effective_proposed,
      'review_request_id',v_review
    );
  END IF;

  IF p_decision='link_existing' THEN
    IF p_existing_student_id IS NULL THEN
      RAISE EXCEPTION 'existing_student_id_required' USING ERRCODE='22023';
    END IF;
    SELECT c.match_score,c.birth_date_matches,c.phone_matches
    INTO v_score,v_birth_match,v_phone_match
    FROM public.find_student_candidates_v2(p_service_id,p_name,p_birth_date,p_phone) c
    WHERE c.student_id=p_existing_student_id;
    IF v_score IS NULL OR v_score < 60 THEN
      RAISE EXCEPTION 'candidate_no_longer_matches' USING ERRCODE='23514';
    END IF;
    IF EXISTS (SELECT 1 FROM public.service_students ss
      WHERE ss.student_id=p_existing_student_id AND ss.service_id=p_service_id) THEN
      RAISE EXCEPTION 'student_already_in_service' USING ERRCODE='23505';
    END IF;
    IF NOT v_super AND NOT v_overall AND NOT v_class_access THEN
      RAISE EXCEPTION 'verified_link_requires_overall_or_target_class_access'
        USING ERRCODE = '42501';
    END IF;
    v_student := p_existing_student_id;
  ELSE
    IF p_existing_student_id IS NOT NULL THEN
      RAISE EXCEPTION 'existing_student_id_not_allowed_for_create_new' USING ERRCODE='22023';
    END IF;
    v_student := pg_catalog.gen_random_uuid();
    BEGIN
      INSERT INTO public.students(
        id,service_id,current_class_id,proposed_class_id,name,birth_date,phone,
        school,grade,enrollment_at,approval_status,photo_path,notes,is_deacon
      ) VALUES (
        v_student,p_service_id,v_effective_class,v_effective_proposed,
        pg_catalog.btrim(p_name),p_birth_date,
        NULLIF(pg_catalog.btrim(COALESCE(p_phone,'')),''),
        COALESCE(NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),''),
        pg_catalog.btrim(p_grade),p_enrollment_date,
        CASE WHEN v_effective_status='active' THEN 'approved'::public.student_approval_status
             ELSE 'pending'::public.student_approval_status END,
        NULLIF(pg_catalog.btrim(COALESCE(p_photo_path,'')),''),
        NULLIF(pg_catalog.btrim(COALESCE(p_notes,'')),''),COALESCE(p_is_deacon,false)
      );
    EXCEPTION WHEN unique_violation THEN
      RAISE EXCEPTION 'possible_duplicate' USING ERRCODE='23505';
    END;
  END IF;

  v_membership := pg_catalog.gen_random_uuid();
  INSERT INTO public.service_students(
    id,student_id,service_id,class_id,proposed_class_id,enrollment_date,
    status,school,grade,is_deacon,notes
  ) VALUES (
    v_membership,v_student,p_service_id,v_effective_class,v_effective_proposed,
    p_enrollment_date,v_effective_status,
    NULLIF(pg_catalog.btrim(COALESCE(p_school,'')),''),
    pg_catalog.btrim(p_grade),COALESCE(p_is_deacon,false),
    NULLIF(pg_catalog.btrim(COALESCE(p_notes,'')),'')
  );

  INSERT INTO public.student_identity_link_events(
    student_id,service_id,membership_id,action,decided_by,match_basis,
    request_fingerprint,idempotency_key
  ) VALUES (
    v_student,p_service_id,v_membership,
    CASE WHEN p_decision='link_existing' THEN 'linked_existing' ELSE 'created_new' END,
    v_actor,
    pg_catalog.jsonb_build_object(
      'server_reverified_candidate',p_decision='link_existing',
      'match_score',v_score,'birth_date_match',COALESCE(v_birth_match,false),
      'phone_match',COALESCE(v_phone_match,false),'import_run_id',p_import_run_id,
      'sensitive_data_included',false
    ),v_fp,p_idempotency_key
  );

  -- Sensitive-data rule: imports MUST NOT upsert student_sensitive_data when
  -- outcome = linked_existing. That global row belongs to the identity owner.
  RETURN pg_catalog.jsonb_build_object(
    'outcome',CASE WHEN p_decision='link_existing' THEN 'linked_existing' ELSE 'created_new' END,
    'student_id',v_student,'membership_id',v_membership,
    'membership_status',v_effective_status,'effective_class_id',v_effective_class,
    'review_request_id',NULL
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) TO authenticated;

COMMENT ON FUNCTION public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
) IS 'Identity-safe service membership registration. Cross-service links require server-side candidate revalidation and service-role authorization. Imports must not write student_sensitive_data for linked_existing outcomes.';






CREATE TEMP TABLE _import_link_runner_results (
  check_name text NOT NULL,
  result text NOT NULL
) ON COMMIT DROP;

DO $runner$
DECLARE
  v_service_a uuid;
  v_service_b uuid;
  v_class_id uuid;
  v_other_class_id uuid;
  v_overall_actor uuid;
  v_target_servant uuid;
  v_wrong_class_servant uuid;
  v_service_b_servant uuid;
  v_super_admin uuid;
  v_student_1 uuid;
  v_student_2 uuid;
  v_student_3 uuid;
  v_student_4 uuid;
  v_name_1 text;
  v_name_2 text;
  v_name_3 text;
  v_name_4 text;
  v_dob_1 date;
  v_dob_2 date;
  v_dob_3 date;
  v_dob_4 date;
  v_phone_1 text;
  v_phone_2 text;
  v_phone_3 text;
  v_phone_4 text;
  v_key uuid := pg_catalog.gen_random_uuid();
  v_result jsonb;
  v_replay jsonb;
  v_msg text;
  v_detail text;
  v_candidate jsonb;
  v_candidate_keys text[];
  v_candidate_ok boolean;
  v_no_other_service_names boolean;
  v_service_a_name text;
  v_service_b_name text;
  v_membership_id uuid;
  v_status text;
  v_class uuid;
  v_idem_different_rejected boolean := false;
BEGIN
  -- Pick service A and a target class that has an active class-level servant.
  SELECT sp.service_id, sp.auth_user_id, sp.class_id
    INTO v_service_a, v_target_servant, v_class_id
  FROM public.servant_profiles sp
  WHERE sp.role::text IN ('class_servant','class_leader')
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
  ORDER BY sp.service_id, sp.class_id, sp.auth_user_id
  LIMIT 1;

  IF v_service_a IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: no active class_servant/class_leader with auth_user_id and class_id');
    RETURN;
  END IF;

  SELECT sp.auth_user_id INTO v_overall_actor
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'overall_leader'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
  ORDER BY sp.auth_user_id
  LIMIT 1;

  IF v_overall_actor IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: selected service has no active overall_leader with auth_user_id');
    RETURN;
  END IF;

  SELECT c.id INTO v_class_id
  FROM public.classes c
  WHERE c.id = v_class_id AND c.service_id = v_service_a;
  IF v_class_id IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: target servant class is missing or belongs to another service');
    RETURN;
  END IF;

  SELECT sp.auth_user_id INTO v_wrong_class_servant
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'class_servant'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
    AND sp.class_id <> v_class_id
  ORDER BY sp.auth_user_id
  LIMIT 1;

  SELECT sp.class_id INTO v_other_class_id
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'class_servant'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
    AND sp.class_id <> v_class_id
  ORDER BY sp.class_id
  LIMIT 1;

  SELECT sp.service_id, sp.auth_user_id
    INTO v_service_b, v_service_b_servant
  FROM public.servant_profiles sp
  WHERE sp.service_id <> v_service_a
    AND sp.role::text IN ('overall_leader','overall_helper','stage_leader','class_leader','class_servant')
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.servant_profiles in_a
      WHERE in_a.service_id = v_service_a
        AND in_a.auth_user_id = sp.auth_user_id
    )
  ORDER BY sp.service_id, sp.auth_user_id
  LIMIT 1;

  SELECT sa.auth_user_id INTO v_super_admin
  FROM public.system_administrators sa
  WHERE sa.status::text = 'active'
    AND sa.auth_user_id IS NOT NULL
  ORDER BY sa.auth_user_id
  LIMIT 1;

  SELECT to_jsonb(s)->>'name' INTO v_service_a_name
  FROM public.services s WHERE s.id = v_service_a;
  SELECT to_jsonb(s)->>'name' INTO v_service_b_name
  FROM public.services s WHERE s.id = v_service_b;

  -- Seed discovery runs as the SQL runner owner so RLS on students does not
  -- hide identities owned by service B. The candidate RPC itself still receives
  -- the overall leader's JWT claims and enforces access to service A.
  CREATE TEMP TABLE _import_link_runner_seed (
    student_id uuid PRIMARY KEY,
    student_name text NOT NULL,
    birth_date date NOT NULL,
    phone text
  ) ON COMMIT DROP;

  INSERT INTO _import_link_runner_seed(student_id,student_name,birth_date,phone)
  SELECT s.id, s.name, s.birth_date, s.phone
  FROM public.students s
  WHERE s.service_id <> v_service_a
    AND s.birth_date IS NOT NULL
    AND s.normalized_name IS NOT NULL
    AND pg_catalog.char_length(s.normalized_name) >= 3
    AND NOT EXISTS (
      SELECT 1 FROM public.service_students ss
      WHERE ss.student_id = s.id AND ss.service_id = v_service_a
    )
  ORDER BY s.id
  LIMIT 100;

  CREATE TEMP TABLE _import_link_runner_candidates (
    student_id uuid PRIMARY KEY,
    student_name text NOT NULL,
    birth_date date NOT NULL,
    phone text
  ) ON COMMIT DROP;

  PERFORM pg_catalog.set_config(
    'request.jwt.claims',
    pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
    true
  );

  INSERT INTO _import_link_runner_candidates(student_id,student_name,birth_date,phone)
  SELECT DISTINCT ON (s.student_id)
    s.student_id,s.student_name,s.birth_date,s.phone
  FROM _import_link_runner_seed s
  CROSS JOIN LATERAL public.find_student_candidates_v2(
    v_service_a,s.student_name,s.birth_date,s.phone
  ) c
  WHERE c.student_id = s.student_id
    AND c.match_score >= 60
    AND c.exists_in_other_service IS TRUE
    AND c.already_in_service IS FALSE
  ORDER BY s.student_id
  LIMIT 4;

  SELECT student_id,student_name,birth_date,phone
    INTO v_student_1,v_name_1,v_dob_1,v_phone_1
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 0 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_2,v_name_2,v_dob_2,v_phone_2
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 1 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_3,v_name_3,v_dob_3,v_phone_3
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 2 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_4,v_name_4,v_dob_4,v_phone_4
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 3 LIMIT 1;

  INSERT INTO _import_link_runner_results VALUES
    ('discovery', CASE
      WHEN v_student_1 IS NULL THEN 'SKIPPED: no qualifying cross-service candidate student'
      ELSE 'PASS: selected service A, eligible actors, target class, and at least one qualifying service-B candidate'
    END);

  -- 1. Overall leader links the first candidate. The exception block is a
  -- savepoint: a failure is recorded and does not abort subsequent checks.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
        v_class_id,NULL,'runner overall leader',NULL
      );
      EXECUTE 'RESET ROLE';

      SELECT ss.id,ss.status,ss.class_id
        INTO v_membership_id,v_status,v_class
      FROM public.service_students ss
      WHERE ss.student_id = v_student_1 AND ss.service_id = v_service_a;

      IF v_result->>'outcome' = 'linked_existing'
         AND v_membership_id IS NOT NULL
         AND v_status = 'active' AND v_class = v_class_id THEN
        INSERT INTO _import_link_runner_results VALUES ('overall leader link','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('overall leader link','FAIL: RPC result or active class membership did not match expectation');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('overall leader link','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('overall leader link','SKIPPED: no candidate student');
  END IF;

  -- 2. Same idempotency key and exact payload must replay the identical JSON.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_replay := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
        v_class_id,NULL,'runner overall leader',NULL
      );
      EXECUTE 'RESET ROLE';
      IF v_replay = v_result THEN
        INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('idempotency exact replay','FAIL: replay JSON differs from first result');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','SKIPPED: no candidate student');
  END IF;

  -- 3. Reusing the same key with a changed payload must be rejected.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
          v_class_id,NULL,'changed payload',NULL
        );
        v_idem_different_rejected := false;
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
        v_idem_different_rejected := v_msg = 'idempotency_key_reused_with_different_payload';
      END;
      EXECUTE 'RESET ROLE';
      IF v_idem_different_rejected THEN
        INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('idempotency changed payload','FAIL: changed payload was not rejected with the expected idempotency error');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','SKIPPED: no candidate student');
  END IF;

  -- 4. A class servant/leader assigned to the target class links candidate 2.
  IF v_target_servant IS NOT NULL AND v_student_2 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_target_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_2,v_name_2,v_dob_2,v_phone_2,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
        v_class_id,NULL,'runner target class servant',NULL
      );
      EXECUTE 'RESET ROLE';

      IF v_result->>'outcome' = 'linked_existing'
         AND EXISTS (
           SELECT 1 FROM public.service_students ss
           WHERE ss.student_id=v_student_2 AND ss.service_id=v_service_a
             AND ss.status='active' AND ss.class_id=v_class_id
         ) THEN
        INSERT INTO _import_link_runner_results VALUES ('target-class servant link','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('target-class servant link','FAIL: RPC result or active class membership did not match expectation');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('target-class servant link','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('target-class servant link','SKIPPED: no target-class servant or second candidate student');
  END IF;

  -- 5. An active class servant assigned to another class must be rejected.
  IF v_wrong_class_servant IS NOT NULL AND v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_wrong_class_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_3,v_name_3,v_dob_3,v_phone_3,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
          v_class_id,NULL,'runner wrong class',NULL
        );
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'verified_link_requires_overall_or_target_class_access' THEN
        INSERT INTO _import_link_runner_results VALUES ('wrong-class servant rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('wrong-class servant rejected','FAIL: expected verified_link_requires_overall_or_target_class_access; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('wrong-class servant rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('wrong-class servant rejected','SKIPPED: no other-class servant or third candidate student');
  END IF;

  -- 6. A servant belonging only to service B cannot access service A.
  IF v_service_b_servant IS NOT NULL AND v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_service_b_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_3,v_name_3,v_dob_3,v_phone_3,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
          v_class_id,NULL,'runner other service',NULL
        );
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'service_access_required' THEN
        INSERT INTO _import_link_runner_results VALUES ('other-service servant rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('other-service servant rejected','FAIL: expected service_access_required; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('other-service servant rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('other-service servant rejected','SKIPPED: no eligible service-B servant or third candidate student');
  END IF;

  -- 7. Direct INSERT by overall leader must fail at the trigger, not via a
  -- forged custom setting. Student 3 is reserved for these direct-insert checks.
  IF v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        INSERT INTO public.service_students(
          student_id,service_id,class_id,enrollment_date,status,grade
        ) VALUES (v_student_3,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'cross_service_identity_link_requires_verified_workflow' THEN
        INSERT INTO _import_link_runner_results VALUES ('direct insert rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('direct insert rejected','FAIL: expected cross_service_identity_link_requires_verified_workflow; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('direct insert rejected','FAIL: '||v_msg);
    END;

    -- 8. A client-controlled GUC must not impersonate the trusted RPC stack.
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      PERFORM pg_catalog.set_config('app.verified_student_link', 'true', true);
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        INSERT INTO public.service_students(
          student_id,service_id,class_id,enrollment_date,status,grade
        ) VALUES (v_student_3,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'cross_service_identity_link_requires_verified_workflow' THEN
        INSERT INTO _import_link_runner_results VALUES ('forged setting direct insert rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('forged setting direct insert rejected','FAIL: expected cross_service_identity_link_requires_verified_workflow; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('forged setting direct insert rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('direct insert rejected','SKIPPED: fewer than three candidate students');
    INSERT INTO _import_link_runner_results VALUES
      ('forged setting direct insert rejected','SKIPPED: fewer than three candidate students');
  END IF;

  -- 9. Super-admin direct insert remains allowed. This is a separate unused
  -- candidate, so the unique (student_id,service_id) constraint is not hit.
  IF v_super_admin IS NOT NULL AND v_student_4 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_super_admin,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      INSERT INTO public.service_students(
        student_id,service_id,class_id,enrollment_date,status,grade
      ) VALUES (v_student_4,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
      EXECUTE 'RESET ROLE';
      IF EXISTS (
        SELECT 1 FROM public.service_students ss
        WHERE ss.student_id=v_student_4 AND ss.service_id=v_service_a
          AND ss.status='active' AND ss.class_id=v_class_id
      ) THEN
        INSERT INTO _import_link_runner_results VALUES ('super-admin direct insert','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('super-admin direct insert','FAIL: membership row not found after insert');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('super-admin direct insert','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('super-admin direct insert','SKIPPED: no active super-admin or fourth candidate student');
  END IF;

  -- 10. Candidate output contract and cross-service indicator. The returned
  -- table contract is exactly the eleven declared columns in the v2 function.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(c))
        INTO v_candidate
      FROM public.find_student_candidates_v2(
        v_service_a,v_name_1,v_dob_1,v_phone_1
      ) c;
      EXECUTE 'RESET ROLE';

      SELECT array_agg(keys.key ORDER BY keys.key) INTO v_candidate_keys
      FROM pg_catalog.jsonb_object_keys(v_candidate->0) AS keys(key);
      v_candidate_ok :=
        v_candidate IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM pg_catalog.jsonb_array_elements(v_candidate) AS candidate_rows(candidate_row)
          WHERE candidate_rows.candidate_row->>'student_id' = v_student_1::text
            AND candidate_rows.candidate_row->>'exists_in_other_service' = 'true'
        )
        AND v_candidate_keys = ARRAY[
          'age','already_in_service','birth_date_matches','display_name',
          'exists_in_other_service','match_score','match_strength',
          'name_similarity','phone_last3','phone_matches','student_id'
        ]::text[]
        AND NOT EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_candidate) AS candidate_rows(candidate_row)
          WHERE (SELECT array_agg(keys.key ORDER BY keys.key)
                 FROM pg_catalog.jsonb_object_keys(candidate_rows.candidate_row) AS keys(key))
                <> ARRAY[
                  'age','already_in_service','birth_date_matches','display_name',
                  'exists_in_other_service','match_score','match_strength',
                  'name_similarity','phone_last3','phone_matches','student_id'
                ]::text[]
        );

      SELECT v_candidate IS NOT NULL AND NOT EXISTS (
        SELECT 1
        FROM public.services svc
        WHERE svc.id <> v_service_a
          AND NULLIF(COALESCE(
                pg_catalog.to_jsonb(svc)->>'name',
                pg_catalog.to_jsonb(svc)->>'service_name',
                pg_catalog.to_jsonb(svc)->>'title'
              ),'') IS NOT NULL
          AND v_candidate::text ILIKE '%' || COALESCE(
                pg_catalog.to_jsonb(svc)->>'name',
                pg_catalog.to_jsonb(svc)->>'service_name',
                pg_catalog.to_jsonb(svc)->>'title'
              ) || '%'
      ) INTO v_no_other_service_names;

      IF v_candidate_ok THEN
        INSERT INTO _import_link_runner_results VALUES ('candidate output contract and other-service flag','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('candidate output contract and other-service flag','FAIL: candidate rows differ from the eleven-column contract or selected row lacks exists_in_other_service=true');
      END IF;
      IF v_no_other_service_names THEN
        INSERT INTO _import_link_runner_results VALUES ('candidate rows hide other service names','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('candidate rows hide other service names','FAIL: a candidate row contains an other-service name');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('candidate output contract and other-service flag','FAIL: '||v_msg);
      INSERT INTO _import_link_runner_results VALUES ('candidate rows hide other service names','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('candidate output contract and other-service flag','SKIPPED: no candidate student');
    INSERT INTO _import_link_runner_results VALUES
      ('candidate rows hide other service names','SKIPPED: no candidate student');
  END IF;

  IF v_wrong_class_servant IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('wrong-class servant discovery','SKIPPED: no active class_servant assigned to a different class in service A');
  END IF;
  IF v_service_b_servant IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('other-service servant discovery','SKIPPED: no active servant in another service without a profile in service A');
  END IF;
  IF v_super_admin IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('super-admin discovery','SKIPPED: no active system administrator');
  END IF;
END;
$runner$;

SELECT check_name, result
FROM _import_link_runner_results
ORDER BY check_name;

ROLLBACK;
