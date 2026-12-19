-- Allow a cross-service membership insert only when the verified v3 RPC
-- has completed candidate revalidation and authorization in this transaction.
CREATE OR REPLACE FUNCTION private.enforce_verified_student_membership_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_identity_service_id uuid;
  v_link_context jsonb;
BEGIN
  SELECT s.service_id INTO v_identity_service_id
  FROM public.students s
  WHERE s.id = NEW.student_id;

  IF v_identity_service_id IS NULL THEN
    RAISE EXCEPTION 'global_student_identity_not_found'
      USING ERRCODE = '23503';
  END IF;

  IF v_identity_service_id <> NEW.service_id THEN
    BEGIN
      v_link_context := NULLIF(
        pg_catalog.current_setting(
          'app.__csm_internal_verified_cross_service_link_9d7c41a8f2b64e3a', true
        ),
        ''
      )::jsonb;
    EXCEPTION WHEN invalid_text_representation THEN
      v_link_context := NULL;
    END;

    IF NOT (SELECT private.is_super_admin())
       AND (
         (SELECT auth.uid()) IS NULL
         OR v_link_context IS NULL
         OR v_link_context->>'actor_id' IS DISTINCT FROM (SELECT auth.uid())::text
         OR v_link_context->>'student_id' IS DISTINCT FROM NEW.student_id::text
         OR v_link_context->>'service_id' IS DISTINCT FROM NEW.service_id::text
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
  v_link_context text;
  v_previous_link_context text;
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

  -- This opaque transaction-local context is set only after candidate revalidation
  -- and role/class authorization. It is never accepted as an RPC parameter.
  IF p_decision = 'link_existing' THEN
    v_previous_link_context := pg_catalog.current_setting(
      'app.__csm_internal_verified_cross_service_link_9d7c41a8f2b64e3a', true
    );
    v_link_context := pg_catalog.jsonb_build_object(
      'actor_id', v_actor,
      'student_id', v_student,
      'service_id', p_service_id
    )::text;
    PERFORM pg_catalog.set_config(
      'app.__csm_internal_verified_cross_service_link_9d7c41a8f2b64e3a',
      v_link_context,
      true
    );
  END IF;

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

  IF p_decision = 'link_existing' THEN
    PERFORM pg_catalog.set_config(
      'app.__csm_internal_verified_cross_service_link_9d7c41a8f2b64e3a',
      '',
      true
    );
  END IF;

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
