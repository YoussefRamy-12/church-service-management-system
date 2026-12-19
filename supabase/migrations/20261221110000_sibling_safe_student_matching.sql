-- Sibling-safe student identity matching.
-- Additive only: no table, index, trigger, or policy changes. The legacy v2
-- registration RPC is replaced to remove its phone-only sibling false positive.

CREATE OR REPLACE FUNCTION private.student_first_name_token(p_normalized_name text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $function$
  SELECT NULLIF(
    pg_catalog.split_part(
      pg_catalog.btrim(COALESCE(p_normalized_name, '')),
      ' ',
      1
    ),
    ''
  );
$function$;

CREATE OR REPLACE FUNCTION private.score_student_match(
  p_candidate_normalized_name text,
  p_input_normalized_name text,
  p_candidate_birth_date date,
  p_input_birth_date date,
  p_candidate_phone text,
  p_input_phone text
)
RETURNS TABLE (
  first_name_matches boolean,
  name_similarity numeric,
  birth_date_matches boolean,
  phone_matches boolean,
  score numeric,
  match_strength text
)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $function$
DECLARE
  v_candidate_first text;
  v_input_first text;
  v_similarity numeric;
  v_birth_matches boolean;
  v_phone_matches boolean;
  v_first_matches boolean;
  v_score numeric;
BEGIN
  v_candidate_first := private.student_first_name_token(
    p_candidate_normalized_name
  );
  v_input_first := private.student_first_name_token(p_input_normalized_name);

  v_similarity := CASE
    WHEN p_candidate_normalized_name IS NULL OR p_input_normalized_name IS NULL
      THEN 0::numeric
    ELSE extensions.similarity(
      p_candidate_normalized_name,
      p_input_normalized_name
    )::numeric
  END;

  v_birth_matches := p_candidate_birth_date IS NOT NULL
    AND p_input_birth_date IS NOT NULL
    AND p_candidate_birth_date = p_input_birth_date;

  v_phone_matches := p_candidate_phone IS NOT NULL
    AND p_input_phone IS NOT NULL
    AND p_candidate_phone = p_input_phone;

  v_first_matches := v_candidate_first IS NOT NULL
    AND v_input_first IS NOT NULL
    AND (
      v_candidate_first = v_input_first
      OR extensions.similarity(v_candidate_first, v_input_first) >= 0.8
    );

  v_score := CASE
    WHEN NOT v_first_matches THEN 0::numeric
    ELSE pg_catalog.round(
      70 * v_similarity
      + 25 * CASE WHEN v_birth_matches THEN 1 ELSE 0 END
      + 5 * CASE WHEN v_phone_matches THEN 1 ELSE 0 END,
      1
    )
  END;

  RETURN QUERY
  SELECT
    v_first_matches,
    v_similarity,
    v_birth_matches,
    v_phone_matches,
    v_score,
    CASE
      WHEN NOT v_first_matches THEN 'none'
      WHEN v_score >= 80 AND (v_birth_matches OR v_phone_matches) THEN 'strong'
      WHEN v_score >= 60 THEN 'probable'
      ELSE 'weak'
    END;
END;
$function$;

REVOKE ALL ON FUNCTION private.student_first_name_token(text)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.score_student_match(text,text,date,date,text,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.student_first_name_token(text),
  private.score_student_match(text,text,date,date,text,text)
  TO authenticated, service_role;

-- Preserve the v1 signature and six-column return type used by the manual flow.
CREATE OR REPLACE FUNCTION public.find_student_candidates(
  p_service_id uuid,
  p_name text,
  p_birth_date date,
  p_phone text
)
RETURNS TABLE (
  student_id uuid,
  display_name text,
  age integer,
  service_names text[],
  already_in_service boolean,
  match_score numeric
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
  WITH scored AS (
    SELECT
      s.id AS candidate_id,
      s.name AS candidate_name,
      s.birth_date AS candidate_birth_date,
      m.score AS candidate_score,
      COALESCE(
        pg_catalog.array_agg(DISTINCT sv.name ORDER BY sv.name)
          FILTER (WHERE sv.id IS NOT NULL),
        ARRAY[]::text[]
      ) AS candidate_services,
      COALESCE(
        pg_catalog.bool_or(ss.service_id = p_service_id),
        false
      ) AS in_requested_service
    FROM public.students AS s
    CROSS JOIN LATERAL private.score_student_match(
      s.normalized_name,
      v_name,
      s.birth_date,
      p_birth_date,
      private.normalize_phone(s.phone),
      v_phone
    ) AS m
    LEFT JOIN public.service_students AS ss
      ON ss.student_id = s.id
     AND ss.status <> 'rejected'
    LEFT JOIN public.services AS sv
      ON sv.id = ss.service_id
    WHERE s.normalized_name OPERATOR(extensions.%) v_name
      AND m.first_name_matches
    GROUP BY s.id, s.name, s.birth_date, m.score
  )
  SELECT
    scored.candidate_id,
    scored.candidate_name,
    CASE
      WHEN scored.candidate_birth_date IS NULL THEN NULL
      ELSE pg_catalog.date_part(
        'year',
        pg_catalog.age(CURRENT_DATE, scored.candidate_birth_date)
      )::integer
    END,
    scored.candidate_services,
    scored.in_requested_service,
    scored.candidate_score
  FROM scored
  ORDER BY scored.candidate_score DESC, scored.candidate_id
  LIMIT 10;
END;
$function$;

-- Preserve the v2 signature and exact eleven-column return type consumed by
-- Flutter and register_service_student_v3.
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
  SELECT
    s.id,
    s.name,
    CASE
      WHEN s.birth_date IS NULL THEN NULL
      ELSE pg_catalog.date_part(
        'year',
        pg_catalog.age(CURRENT_DATE, s.birth_date)
      )::integer
    END,
    m.score,
    pg_catalog.round(m.name_similarity, 4),
    m.birth_date_matches,
    m.phone_matches,
    CASE
      WHEN private.normalize_phone(s.phone) IS NULL THEN NULL
      ELSE pg_catalog.right(private.normalize_phone(s.phone), 3)
    END,
    EXISTS (
      SELECT 1
      FROM public.service_students AS ss
      WHERE ss.student_id = s.id
        AND ss.service_id = p_service_id
        AND ss.status <> 'rejected'
    ),
    EXISTS (
      SELECT 1
      FROM public.service_students AS ss
      WHERE ss.student_id = s.id
        AND ss.service_id <> p_service_id
        AND ss.status <> 'rejected'
    ),
    m.match_strength
  FROM public.students AS s
  CROSS JOIN LATERAL private.score_student_match(
    s.normalized_name,
    v_name,
    s.birth_date,
    p_birth_date,
    private.normalize_phone(s.phone),
    v_phone
  ) AS m
  WHERE s.normalized_name OPERATOR(extensions.%) v_name
    AND m.first_name_matches
  ORDER BY m.score DESC, s.id
  LIMIT 10;
END;
$function$;


-- Keep the legacy manual-registration RPC consistent with the new match gate.
CREATE OR REPLACE FUNCTION public.register_service_student_v2(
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
  p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid;
  v_is_super_admin boolean;
  v_is_overall_admin boolean;
  v_class_access boolean;
  v_student_id uuid;
  v_membership_id uuid;
  v_review_request_id uuid;
  v_existing_event public.student_identity_link_events%ROWTYPE;
  v_existing_request public.student_identity_review_requests%ROWTYPE;
  v_fingerprint text;
  v_normalized_name text;
  v_normalized_phone text;
  v_strong_student_id uuid;
  v_candidate_ids uuid[];
  v_match_score numeric;
  v_previous_link_flag text;
  v_previous_student_id text;
  v_previous_service_id text;
BEGIN
  v_actor_id := (SELECT auth.uid());
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'idempotency_key_required' USING ERRCODE = '22023';
  END IF;
  IF p_decision NOT IN ('link_existing', 'create_new', 'send_for_review') THEN
    RAISE EXCEPTION 'invalid_identity_decision' USING ERRCODE = '22023';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(pg_catalog.btrim(p_name), '') IS NULL
     OR p_birth_date IS NULL
     OR NULLIF(pg_catalog.btrim(p_grade), '') IS NULL
     OR p_enrollment_date IS NULL THEN
    RAISE EXCEPTION 'required_student_fields_missing' USING ERRCODE = '22023';
  END IF;
  IF p_status NOT IN ('pending', 'active') THEN
    RAISE EXCEPTION 'invalid_initial_membership_status' USING ERRCODE = '22023';
  END IF;
  IF p_status = 'pending'
     AND (p_proposed_class_id IS NULL OR p_class_id IS NOT NULL) THEN
    RAISE EXCEPTION 'pending_membership_requires_proposed_class' USING ERRCODE = '23514';
  END IF;
  IF p_status = 'active'
     AND (p_class_id IS NULL OR p_proposed_class_id IS NOT NULL) THEN
    RAISE EXCEPTION 'active_membership_requires_current_class' USING ERRCODE = '23514';
  END IF;

  v_is_super_admin := (SELECT private.is_super_admin());
  v_is_overall_admin :=
    (SELECT private.is_overall_admin_for_service(p_service_id));
  v_class_access := (SELECT private.can_access_class(
    COALESCE(p_class_id, p_proposed_class_id)
  ));
  IF NOT v_is_super_admin AND NOT v_is_overall_admin AND NOT v_class_access THEN
    RAISE EXCEPTION 'membership_write_not_authorized' USING ERRCODE = '42501';
  END IF;

  IF p_class_id IS NOT NULL AND NOT (SELECT private.can_access_class(p_class_id))
     AND NOT v_is_super_admin AND NOT v_is_overall_admin THEN
    RAISE EXCEPTION 'membership_class_not_authorized' USING ERRCODE = '42501';
  END IF;
  IF p_proposed_class_id IS NOT NULL
     AND NOT (SELECT private.can_access_class(p_proposed_class_id))
     AND NOT v_is_super_admin AND NOT v_is_overall_admin THEN
    RAISE EXCEPTION 'membership_class_not_authorized' USING ERRCODE = '42501';
  END IF;

  v_normalized_name := private.normalize_ar_name(p_name);
  v_normalized_phone := private.normalize_phone(p_phone);
  v_fingerprint := pg_catalog.md5(
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'service_id', p_service_id,
      'decision', p_decision,
      'existing_student_id', p_existing_student_id,
      'name', v_normalized_name,
      'birth_date', p_birth_date,
      'phone', v_normalized_phone,
      'photo_path', p_photo_path,
      'school', p_school,
      'grade', p_grade,
      'is_deacon', p_is_deacon,
      'enrollment_date', p_enrollment_date,
      'status', p_status,
      'class_id', p_class_id,
      'proposed_class_id', p_proposed_class_id,
      'notes', p_notes
    ))::text
  );

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_actor_id::text || p_idempotency_key::text, 0)
  );

  SELECT e.* INTO v_existing_event
  FROM public.student_identity_link_events AS e
  WHERE e.decided_by = v_actor_id
    AND e.idempotency_key = p_idempotency_key
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing_event.request_fingerprint <> v_fingerprint THEN
      RAISE EXCEPTION 'idempotency_key_reused_with_different_payload'
        USING ERRCODE = '22023';
    END IF;
    IF v_existing_event.action = 'sent_for_review' THEN
      RETURN pg_catalog.jsonb_build_object(
        'decision', 'send_for_review',
        'status', 'pending',
        'student_id', NULL,
        'membership_id', NULL,
        'review_request_id', v_existing_event.review_request_id
      );
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'decision', v_existing_event.action,
      'status', 'complete',
      'student_id', v_existing_event.student_id,
      'membership_id', v_existing_event.membership_id,
      'review_request_id', NULL
    );
  END IF;

  IF p_decision = 'send_for_review' THEN
    SELECT COALESCE(
      pg_catalog.array_agg(c.student_id ORDER BY c.match_score DESC, c.student_id),
      ARRAY[]::uuid[]
    )
    INTO v_candidate_ids
    FROM public.find_student_candidates(
      p_service_id, p_name, p_birth_date, p_phone
    ) AS c;

    INSERT INTO public.student_identity_review_requests (
      service_id, requested_by, proposed_student_data, candidate_student_ids,
      idempotency_key, request_fingerprint
    )
    VALUES (
      p_service_id,
      v_actor_id,
      pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
        'name', pg_catalog.btrim(p_name),
        'birth_date', p_birth_date,
        'phone', NULLIF(pg_catalog.btrim(COALESCE(p_phone, '')), ''),
        'photo_path', NULLIF(pg_catalog.btrim(COALESCE(p_photo_path, '')), ''),
        'school', NULLIF(pg_catalog.btrim(COALESCE(p_school, '')), ''),
        'grade', pg_catalog.btrim(p_grade),
        'is_deacon', COALESCE(p_is_deacon, false),
        'enrollment_date', p_enrollment_date,
        'status', p_status,
        'class_id', p_class_id,
        'proposed_class_id', p_proposed_class_id
      )),
      v_candidate_ids,
      p_idempotency_key,
      v_fingerprint
    )
    ON CONFLICT (requested_by, idempotency_key) DO NOTHING
    RETURNING id INTO v_review_request_id;

    IF v_review_request_id IS NULL THEN
      SELECT r.* INTO v_existing_request
      FROM public.student_identity_review_requests AS r
      WHERE r.requested_by = v_actor_id
        AND r.idempotency_key = p_idempotency_key
      FOR UPDATE;
      IF v_existing_request.request_fingerprint <> v_fingerprint THEN
        RAISE EXCEPTION 'idempotency_key_reused_with_different_payload'
          USING ERRCODE = '22023';
      END IF;
      v_review_request_id := v_existing_request.id;
    END IF;

    INSERT INTO public.student_identity_link_events (
      service_id, action, decided_by, match_basis,
      request_fingerprint, idempotency_key, review_request_id
    )
    VALUES (
      p_service_id,
      'sent_for_review',
      v_actor_id,
      pg_catalog.jsonb_build_object(
        'candidate_count', pg_catalog.cardinality(v_candidate_ids),
        'sensitive_data_included', false
      ),
      v_fingerprint,
      p_idempotency_key,
      v_review_request_id
    );

    RETURN pg_catalog.jsonb_build_object(
      'decision', 'send_for_review',
      'status', 'pending',
      'student_id', NULL,
      'membership_id', NULL,
      'review_request_id', v_review_request_id
    );
  END IF;

  IF p_decision = 'link_existing' THEN
    IF p_existing_student_id IS NULL THEN
      RAISE EXCEPTION 'existing_student_id_required' USING ERRCODE = '22023';
    END IF;

    SELECT c.match_score INTO v_match_score
    FROM public.find_student_candidates(
      p_service_id, p_name, p_birth_date, p_phone
    ) AS c
    WHERE c.student_id = p_existing_student_id;

    IF v_match_score IS NULL OR v_match_score < 60 THEN
      RAISE EXCEPTION 'candidate_no_longer_matches' USING ERRCODE = '23514';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.service_students AS ss
      WHERE ss.student_id = p_existing_student_id
        AND ss.service_id = p_service_id
    ) THEN
      RAISE EXCEPTION 'student_already_in_service' USING ERRCODE = '23505';
    END IF;

    v_student_id := p_existing_student_id;
    v_membership_id := pg_catalog.gen_random_uuid();
    v_previous_link_flag := pg_catalog.current_setting('app.verified_link', true);
    v_previous_student_id := pg_catalog.current_setting('app.verified_student_id', true);
    v_previous_service_id := pg_catalog.current_setting('app.verified_service_id', true);
    PERFORM pg_catalog.set_config('app.verified_link', 'on', true);
    PERFORM pg_catalog.set_config('app.verified_student_id', v_student_id::text, true);
    PERFORM pg_catalog.set_config('app.verified_service_id', p_service_id::text, true);

    INSERT INTO public.service_students (
      id, student_id, service_id, class_id, proposed_class_id, enrollment_date,
      status, school, grade, is_deacon, notes
    )
    VALUES (
      v_membership_id, v_student_id, p_service_id, p_class_id, p_proposed_class_id,
      p_enrollment_date, p_status,
      NULLIF(pg_catalog.btrim(COALESCE(p_school, '')), ''),
      pg_catalog.btrim(p_grade),
      COALESCE(p_is_deacon, false),
      NULLIF(pg_catalog.btrim(COALESCE(p_notes, '')), '')
    );

    PERFORM pg_catalog.set_config(
      'app.verified_link', COALESCE(v_previous_link_flag, 'off'), true
    );
    PERFORM pg_catalog.set_config(
      'app.verified_student_id', COALESCE(v_previous_student_id, ''), true
    );
    PERFORM pg_catalog.set_config(
      'app.verified_service_id', COALESCE(v_previous_service_id, ''), true
    );

    INSERT INTO public.student_identity_link_events (
      student_id, service_id, membership_id, action, decided_by,
      match_basis, request_fingerprint, idempotency_key
    )
    VALUES (
      v_student_id, p_service_id, v_membership_id, 'linked_existing', v_actor_id,
      pg_catalog.jsonb_build_object(
        'server_reverified_candidate', true,
        'name_similarity', v_match_score,
        'birth_date_match', EXISTS (
          SELECT 1 FROM public.students AS s
          WHERE s.id = v_student_id AND s.birth_date = p_birth_date
        ),
        'phone_match', EXISTS (
          SELECT 1 FROM public.students AS s
          WHERE s.id = v_student_id
            AND private.normalize_phone(s.phone) = v_normalized_phone
            AND v_normalized_phone IS NOT NULL
        ),
        'sensitive_data_included', false
      ),
      v_fingerprint,
      p_idempotency_key
    );
  ELSE
    IF p_existing_student_id IS NOT NULL THEN
      RAISE EXCEPTION 'existing_student_id_not_allowed_for_create_new'
        USING ERRCODE = '22023';
    END IF;

    SELECT s.id INTO v_strong_student_id
    FROM public.students AS s
    CROSS JOIN LATERAL private.score_student_match(
      s.normalized_name,
      v_normalized_name,
      s.birth_date,
      p_birth_date,
      private.normalize_phone(s.phone),
      v_normalized_phone
    ) AS candidate_match
    WHERE candidate_match.first_name_matches
      AND (
        (
          s.normalized_name = v_normalized_name
          AND s.birth_date = p_birth_date
        )
        OR (
          v_normalized_phone IS NOT NULL
          AND private.normalize_phone(s.phone) = v_normalized_phone
          AND candidate_match.score >= 60
        )
      )
    ORDER BY
      CASE
        WHEN s.normalized_name = v_normalized_name
          AND s.birth_date = p_birth_date THEN 0
        ELSE 1
      END,
      candidate_match.score DESC,
      s.id
    LIMIT 1;

    IF v_strong_student_id IS NOT NULL THEN
      IF EXISTS (
        SELECT 1 FROM public.students AS s
        WHERE s.id = v_strong_student_id
          AND s.normalized_name = v_normalized_name
          AND s.birth_date = p_birth_date
      ) THEN
        -- The universal unique index is the final duplicate barrier, including
        -- for super-admins. A phone-only match can be overridden by a human admin.
        RAISE EXCEPTION 'possible_duplicate' USING ERRCODE = '23505';
      ELSIF NOT v_is_super_admin THEN
        RAISE EXCEPTION 'possible_duplicate' USING ERRCODE = '23505';
      END IF;
    END IF;

    v_student_id := pg_catalog.gen_random_uuid();
    v_membership_id := pg_catalog.gen_random_uuid();

    BEGIN
      INSERT INTO public.students (
        id, service_id, current_class_id, proposed_class_id, name, birth_date,
        phone, school, grade, enrollment_at, approval_status, photo_path, notes,
        is_deacon
      )
      VALUES (
        v_student_id, p_service_id, p_class_id, p_proposed_class_id,
        pg_catalog.btrim(p_name), p_birth_date,
        NULLIF(pg_catalog.btrim(COALESCE(p_phone, '')), ''),
        COALESCE(NULLIF(pg_catalog.btrim(COALESCE(p_school, '')), ''), ''),
        pg_catalog.btrim(p_grade), p_enrollment_date,
        CASE WHEN p_status = 'active'
          THEN 'approved'::public.student_approval_status
          ELSE 'pending'::public.student_approval_status END,
        NULLIF(pg_catalog.btrim(COALESCE(p_photo_path, '')), ''),
        NULLIF(pg_catalog.btrim(COALESCE(p_notes, '')), ''),
        COALESCE(p_is_deacon, false)
      );
    EXCEPTION WHEN unique_violation THEN
      RAISE EXCEPTION 'possible_duplicate' USING ERRCODE = '23505';
    END;

    INSERT INTO public.service_students (
      id, student_id, service_id, class_id, proposed_class_id, enrollment_date,
      status, school, grade, is_deacon, notes
    )
    VALUES (
      v_membership_id, v_student_id, p_service_id, p_class_id, p_proposed_class_id,
      p_enrollment_date, p_status,
      NULLIF(pg_catalog.btrim(COALESCE(p_school, '')), ''),
      pg_catalog.btrim(p_grade),
      COALESCE(p_is_deacon, false),
      NULLIF(pg_catalog.btrim(COALESCE(p_notes, '')), '')
    );

    INSERT INTO public.student_identity_link_events (
      student_id, service_id, membership_id, action, decided_by,
      match_basis, request_fingerprint, idempotency_key
    )
    VALUES (
      v_student_id, p_service_id, v_membership_id, 'created_new', v_actor_id,
      pg_catalog.jsonb_build_object(
        'strong_phone_match_overridden', v_strong_student_id IS NOT NULL,
        'super_admin_override', v_strong_student_id IS NOT NULL AND v_is_super_admin,
        'sensitive_data_included', false
      ),
      v_fingerprint,
      p_idempotency_key
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'decision', p_decision,
    'status', 'complete',
    'student_id', v_student_id,
    'membership_id', v_membership_id,
    'review_request_id', NULL
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.register_service_student_v2(
  uuid, text, uuid, text, date, text, text, text, text, boolean,
  timestamptz, text, uuid, uuid, uuid, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_service_student_v2(
  uuid, text, uuid, text, date, text, text, text, text, boolean,
  timestamptz, text, uuid, uuid, uuid, text
) TO authenticated;
