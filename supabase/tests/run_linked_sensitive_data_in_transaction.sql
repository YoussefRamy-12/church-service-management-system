BEGIN;

-- Apply the additive migration inside this transaction. No fixtures are created;
-- every test target and actor is discovered from existing rows. Final ROLLBACK
-- removes the temporary policy/function/table and all test writes/log rows.

-- Shared confidential identity data for linked students.
-- Additive only: existing student_sensitive_data policies and DML policies are untouched.

CREATE POLICY student_sensitive_data_shared_membership_select
ON public.student_sensitive_data
AS PERMISSIVE
FOR SELECT
TO authenticated
USING (
  (SELECT private.is_super_admin())
  OR EXISTS (
    SELECT 1
    FROM public.service_students ss
    WHERE ss.student_id::text = student_sensitive_data.student_id::text
      AND ss.status <> 'rejected'
      AND (
        (SELECT private.is_overall_admin_for_service(ss.service_id))
        OR (
          SELECT private.can_access_class(
            COALESCE(ss.class_id, ss.proposed_class_id)
          )
        )
      )
  )
);

CREATE TABLE public.student_sensitive_data_merge_log (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  student_id text NOT NULL,
  service_id uuid NOT NULL,
  membership_id uuid NOT NULL,
  actor uuid NOT NULL,
  filled_columns text[] NOT NULL DEFAULT ARRAY[]::text[],
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

ALTER TABLE public.student_sensitive_data_merge_log ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.student_sensitive_data_merge_log
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.student_sensitive_data_merge_log TO authenticated;

CREATE POLICY student_sensitive_data_merge_log_super_admin_select
ON public.student_sensitive_data_merge_log
AS PERMISSIVE
FOR SELECT
TO authenticated
USING ((SELECT private.is_super_admin()));

CREATE OR REPLACE FUNCTION public.merge_linked_student_sensitive_data(
  p_service_id uuid,
  p_membership_id uuid,
  p_data jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid;
  v_student_id text;
  v_student_id_data_type text;
  v_class_id uuid;
  v_proposed_class_id uuid;
  v_membership_status text;
  v_has_access boolean;
  v_data jsonb := '{}'::jsonb;
  v_created boolean := false;
  v_rows bigint := 0;
  v_column text;
  v_value jsonb;
  v_data_type text;
  v_text text;
  v_numeric numeric;
  v_integer integer;
  v_is_empty boolean;
  v_filled_columns text[] := ARRAY[]::text[];
  v_skipped_columns text[] := ARRAY[]::text[];
  v_whitelist text[] := ARRAY[
    'guardian_name',
    'guardian_phone',
    'family_information',
    'financial_status',
    'address',
    'emergency_contact',
    'medical_allergy_info',
    'father_job',
    'father_phone',
    'mother_name',
    'mother_job',
    'mother_phone',
    'family_size',
    'birth_order',
    'address_building',
    'address_street',
    'address_floor',
    'address_apartment',
    'medical_notes',
    'confessor',
    'confidential_notes',
    'study_year',
    'emergency_phone'
  ];
BEGIN
  v_actor := (SELECT auth.uid());
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;

  IF p_service_id IS NULL OR p_membership_id IS NULL THEN
    RAISE EXCEPTION 'membership_required' USING ERRCODE = '22023';
  END IF;

  SELECT
    ss.student_id::text,
    ss.class_id,
    ss.proposed_class_id,
    ss.status
  INTO
    v_student_id,
    v_class_id,
    v_proposed_class_id,
    v_membership_status
  FROM public.service_students ss
  WHERE ss.id = p_membership_id
    AND ss.service_id = p_service_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'membership_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_membership_status = 'rejected' THEN
    RAISE EXCEPTION 'rejected_membership_not_allowed' USING ERRCODE = '42501';
  END IF;

  v_has_access :=
    (SELECT private.is_super_admin())
    OR (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (
      SELECT private.can_access_class(
        COALESCE(v_class_id, v_proposed_class_id)
      )
    );

  IF NOT COALESCE(v_has_access, false) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;

  IF p_data IS NOT NULL AND pg_catalog.jsonb_typeof(p_data) = 'object' THEN
    v_data := p_data;
  END IF;

  -- The repository has historical text and UUID definitions for this key.
  -- Detect the deployed type and bind it explicitly instead of assuming either.
  SELECT c.data_type
  INTO v_student_id_data_type
  FROM information_schema.columns c
  WHERE c.table_schema = 'public'
    AND c.table_name = 'student_sensitive_data'
    AND c.column_name = 'student_id';

  IF v_student_id_data_type IS NULL THEN
    RAISE EXCEPTION 'student_sensitive_data_student_id_column_missing';
  END IF;

  -- Create the shared row only when absent. The unique student_id key serializes
  -- competing first writers; the subsequent row lock serializes all field merges.
  IF v_student_id_data_type = 'uuid' THEN
    EXECUTE
      'INSERT INTO public.student_sensitive_data (student_id)
       VALUES ($1::uuid)
       ON CONFLICT (student_id) DO NOTHING'
    USING v_student_id;
  ELSE
    EXECUTE
      'INSERT INTO public.student_sensitive_data (student_id)
       VALUES ($1)
       ON CONFLICT (student_id) DO NOTHING'
    USING v_student_id;
  END IF;

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_created := (v_rows = 1);

  PERFORM 1
  FROM public.student_sensitive_data sd
  WHERE sd.student_id::text = v_student_id
  FOR UPDATE;

  FOREACH v_column IN ARRAY v_whitelist LOOP
    v_value := v_data -> v_column;
    IF v_value IS NULL OR pg_catalog.jsonb_typeof(v_value) = 'null' THEN
      CONTINUE;
    END IF;

    -- Do not assume every deployment has every legacy/optional field. Only
    -- operate on whitelisted columns that actually exist in this table.
    SELECT c.data_type
    INTO v_data_type
    FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = 'student_sensitive_data'
      AND c.column_name = v_column;

    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    IF v_column IN ('family_size', 'birth_order') THEN
      IF v_data_type <> 'integer'
         OR pg_catalog.jsonb_typeof(v_value) <> 'number' THEN
        CONTINUE;
      END IF;

      BEGIN
        v_numeric := (v_value #>> '{}')::numeric;
      EXCEPTION
        WHEN invalid_text_representation OR numeric_value_out_of_range THEN
          CONTINUE;
      END;

      IF v_numeric <> pg_catalog.trunc(v_numeric)
         OR v_numeric < -2147483648
         OR v_numeric > 2147483647 THEN
        CONTINUE;
      END IF;
      v_integer := v_numeric::integer;

      EXECUTE pg_catalog.format(
        'SELECT %I IS NULL FROM public.student_sensitive_data WHERE student_id::text = $1',
        v_column
      )
      INTO v_is_empty
      USING v_student_id;

      IF NOT COALESCE(v_is_empty, false) THEN
        v_skipped_columns := pg_catalog.array_append(v_skipped_columns, v_column);
        CONTINUE;
      END IF;

      BEGIN
        EXECUTE pg_catalog.format(
          'UPDATE public.student_sensitive_data
             SET %I = $1, updated_at = pg_catalog.now()
           WHERE student_id::text = $2',
          v_column
        )
        USING v_integer, v_student_id;
        GET DIAGNOSTICS v_rows = ROW_COUNT;
      EXCEPTION
        WHEN check_violation THEN
          v_rows := 0;
      END;

      IF v_rows = 1 THEN
        v_filled_columns := pg_catalog.array_append(v_filled_columns, v_column);
      END IF;
      CONTINUE;
    END IF;

    IF v_data_type NOT IN ('text', 'character varying', 'character')
       OR pg_catalog.jsonb_typeof(v_value) <> 'string' THEN
      CONTINUE;
    END IF;

    v_text := pg_catalog.btrim(v_value #>> '{}', E' \t\n\r\f');
    IF v_text = '' THEN
      CONTINUE;
    END IF;

    EXECUTE pg_catalog.format(
      'SELECT %1$I IS NULL OR pg_catalog.btrim(%1$I, $3) = $2
         FROM public.student_sensitive_data
        WHERE student_id::text = $1',
      v_column
    )
    INTO v_is_empty
    USING v_student_id, '', E' \t\n\r\f';

    IF NOT COALESCE(v_is_empty, false) THEN
      v_skipped_columns := pg_catalog.array_append(v_skipped_columns, v_column);
      CONTINUE;
    END IF;

    BEGIN
      EXECUTE pg_catalog.format(
        'UPDATE public.student_sensitive_data
            SET %I = $1, updated_at = pg_catalog.now()
          WHERE student_id::text = $2',
        v_column
      )
      USING v_text, v_student_id;
      GET DIAGNOSTICS v_rows = ROW_COUNT;
    EXCEPTION
      WHEN check_violation THEN
        v_rows := 0;
    END;

    IF v_rows = 1 THEN
      v_filled_columns := pg_catalog.array_append(v_filled_columns, v_column);
    END IF;
  END LOOP;

  -- Audit metadata only. Confidential values are deliberately never copied here.
  INSERT INTO public.student_sensitive_data_merge_log (
    student_id, service_id, membership_id, actor, filled_columns
  ) VALUES (
    v_student_id, p_service_id, p_membership_id, v_actor, v_filled_columns
  );

  RETURN pg_catalog.jsonb_build_object(
    'student_id', v_student_id,
    'created', v_created,
    'filled_columns', pg_catalog.to_jsonb(v_filled_columns),
    'skipped_columns', pg_catalog.to_jsonb(v_skipped_columns)
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.merge_linked_student_sensitive_data(uuid, uuid, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.merge_linked_student_sensitive_data(uuid, uuid, jsonb)
  TO authenticated;

CREATE TEMP TABLE _linked_sensitive_merge_results (
  check_name text NOT NULL,
  result text NOT NULL
) ON COMMIT DROP;

DO $runner$
DECLARE
  v_student_id text;
  v_service_id uuid;
  v_membership_id uuid;
  v_membership_class_id uuid;
  v_membership_proposed_class_id uuid;
  v_overall_actor uuid;
  v_unrelated_actor uuid;
  v_wrong_class_actor uuid;

  v_merge_student_id text;
  v_merge_service_id uuid;
  v_merge_membership_id uuid;
  v_merge_actor uuid;
  v_merge_before_father_job text;
  v_merge_unauthorized_actor uuid;

  v_owner_service_id uuid;
  v_owner_actor uuid;

  v_visible bigint := 0;
  v_updated bigint := 0;
  v_result jsonb;
  v_rejected boolean := false;
  v_actual_address text;
  v_actual_father_job text;
  v_log_columns text[];
  v_bad_log_columns bigint := 0;
  v_error text;
BEGIN
  -- Discover a real cross-service identity, its non-rejected membership,
  -- and an overall leader/helper of the membership service.
  SELECT
    s.id::text,
    ss.service_id,
    ss.id,
    ss.class_id,
    ss.proposed_class_id,
    sp.auth_user_id
  INTO
    v_student_id,
    v_service_id,
    v_membership_id,
    v_membership_class_id,
    v_membership_proposed_class_id,
    v_overall_actor
  FROM public.students s
  JOIN public.service_students ss ON ss.student_id = s.id
  JOIN public.student_sensitive_data sd ON sd.student_id::text = s.id::text
  JOIN public.servant_profiles sp ON sp.service_id = ss.service_id
  WHERE s.service_id <> ss.service_id
    AND ss.status <> 'rejected'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.role::text IN ('overall_leader', 'overall_helper')
    AND NOT EXISTS (
      SELECT 1 FROM public.system_administrators sa
      WHERE sa.auth_user_id = sp.auth_user_id AND sa.status::text = 'active'
    )
  ORDER BY ss.service_id, s.id, sp.auth_user_id
  LIMIT 1;

  -- An unrelated active servant must not have a non-rejected membership
  -- for the selected identity in their service.
  IF v_student_id IS NOT NULL THEN
    SELECT sp.auth_user_id
    INTO v_unrelated_actor
    FROM public.servant_profiles sp
    WHERE sp.account_status::text = 'active'
      AND sp.auth_user_id IS NOT NULL
      AND sp.role::text IN (
        'overall_leader','overall_helper','stage_leader',
        'class_leader','class_servant'
      )
      AND sp.service_id <> v_service_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.service_students ss
        JOIN public.servant_profiles sp2
          ON sp2.service_id = ss.service_id
         AND sp2.auth_user_id = sp.auth_user_id
         AND sp2.account_status::text = 'active'
        WHERE ss.student_id = v_student_id::uuid
          AND ss.status <> 'rejected'
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.system_administrators sa
        WHERE sa.auth_user_id = sp.auth_user_id AND sa.status::text = 'active'
      )
    ORDER BY sp.service_id, sp.auth_user_id
    LIMIT 1;
  END IF;

  -- A class servant in the membership service but assigned to another class.
  IF v_student_id IS NOT NULL
     AND COALESCE(v_membership_class_id, v_membership_proposed_class_id) IS NOT NULL THEN
    SELECT sp.auth_user_id
    INTO v_wrong_class_actor
    FROM public.servant_profiles sp
    WHERE sp.service_id = v_service_id
      AND sp.role::text = 'class_servant'
      AND sp.account_status::text = 'active'
      AND sp.auth_user_id IS NOT NULL
      AND sp.class_id IS NOT NULL
      AND sp.class_id <> COALESCE(v_membership_class_id, v_membership_proposed_class_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.service_students ss2
        JOIN public.servant_profiles sp2
          ON sp2.service_id = ss2.service_id
         AND sp2.auth_user_id = sp.auth_user_id
         AND sp2.account_status::text = 'active'
        WHERE ss2.student_id = v_student_id::uuid
          AND ss2.service_id <> v_service_id
          AND ss2.status <> 'rejected'
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.system_administrators sa
        WHERE sa.auth_user_id = sp.auth_user_id AND sa.status::text = 'active'
      )
    ORDER BY sp.auth_user_id
    LIMIT 1;
  END IF;

  -- Find a real row with one empty field and one non-empty field, plus an
  -- overall leader/helper of a non-rejected membership for that identity.
  SELECT
    sd.student_id,
    ss.service_id,
    ss.id,
    sp.auth_user_id,
    sd.father_job
  INTO
    v_merge_student_id,
    v_merge_service_id,
    v_merge_membership_id,
    v_merge_actor,
    v_merge_before_father_job
  FROM public.student_sensitive_data sd
  JOIN public.students s ON s.id::text = sd.student_id::text
  JOIN public.service_students ss ON ss.student_id = s.id
  JOIN public.servant_profiles sp ON sp.service_id = ss.service_id
  WHERE ss.status <> 'rejected'
    AND NULLIF(pg_catalog.btrim(sd.address), '') IS NULL
    AND NULLIF(pg_catalog.btrim(sd.father_job), '') IS NOT NULL
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.role::text IN ('overall_leader', 'overall_helper')
  ORDER BY ss.service_id, sd.student_id, sp.auth_user_id
  LIMIT 1;

  IF v_merge_student_id IS NOT NULL THEN
    SELECT sp.auth_user_id
    INTO v_merge_unauthorized_actor
    FROM public.servant_profiles sp
    WHERE sp.account_status::text = 'active'
      AND sp.auth_user_id IS NOT NULL
      AND sp.role::text IN (
        'overall_leader','overall_helper','stage_leader',
        'class_leader','class_servant'
      )
      AND sp.service_id <> v_merge_service_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.service_students ss
        JOIN public.servant_profiles sp2
          ON sp2.service_id = ss.service_id
         AND sp2.auth_user_id = sp.auth_user_id
         AND sp2.account_status::text = 'active'
        WHERE ss.student_id = v_merge_student_id::uuid
          AND ss.status <> 'rejected'
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.system_administrators sa
        WHERE sa.auth_user_id = sp.auth_user_id AND sa.status::text = 'active'
      )
    ORDER BY sp.service_id, sp.auth_user_id
    LIMIT 1;
  END IF;

  -- 1. A leader/helper of a service with a non-rejected membership can read
  -- the shared row even when students.service_id points at another service.
  BEGIN
    IF v_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('1 cross-service member read', 'SKIPPED: no real cross-service student with sensitive data and an eligible service leader/helper');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_overall_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      SELECT pg_catalog.count(*) INTO v_visible
      FROM public.student_sensitive_data sd
      WHERE sd.student_id::text = v_student_id;
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '1 cross-service member read',
        CASE WHEN v_visible = 1 THEN 'PASS'
             ELSE 'FAIL: eligible overall leader/helper could not read the shared row' END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('1 cross-service member read', 'FAIL: ' || v_error);
  END;

  -- 2. A servant in a service with no non-rejected membership cannot read it.
  BEGIN
    IF v_student_id IS NULL OR v_unrelated_actor IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('2 unrelated service denied', 'SKIPPED: no qualifying unrelated active servant or cross-service target');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_unrelated_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      SELECT pg_catalog.count(*) INTO v_visible
      FROM public.student_sensitive_data sd
      WHERE sd.student_id::text = v_student_id;
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '2 unrelated service denied',
        CASE WHEN v_visible = 0 THEN 'PASS'
             ELSE 'FAIL: unrelated service servant could read the shared row' END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('2 unrelated service denied', 'FAIL: ' || v_error);
  END;

  -- 3. A class servant of a different class in the membership service cannot read it.
  BEGIN
    IF v_student_id IS NULL OR v_wrong_class_actor IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('3 wrong class denied', 'SKIPPED: no target membership class or active different-class servant');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_wrong_class_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      SELECT pg_catalog.count(*) INTO v_visible
      FROM public.student_sensitive_data sd
      WHERE sd.student_id::text = v_student_id;
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '3 wrong class denied',
        CASE WHEN v_visible = 0 THEN 'PASS'
             ELSE 'FAIL: different-class servant could read the shared row' END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('3 wrong class denied', 'FAIL: ' || v_error);
  END;

  -- 4. Merge fills an empty address, but preserves the existing non-empty father_job.
  BEGIN
    IF v_merge_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('4 fill-only merge', 'SKIPPED: no real accessible sensitive row with empty address and non-empty father_job');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_merge_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.merge_linked_student_sensitive_data(
        v_merge_service_id,
        v_merge_membership_id,
        pg_catalog.jsonb_build_object(
          'address', '__linked_sensitive_merge_test__',
          'father_job', '__must_not_overwrite__'
        )
      );
      SELECT sd.address, sd.father_job
      INTO v_actual_address, v_actual_father_job
      FROM public.student_sensitive_data sd
      WHERE sd.student_id::text = v_merge_student_id;
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '4 fill-only merge',
        CASE
          WHEN v_result->'filled_columns' ? 'address'
           AND v_result->'skipped_columns' ? 'father_job'
           AND v_actual_address = '__linked_sensitive_merge_test__'
           AND v_actual_father_job = v_merge_before_father_job
          THEN 'PASS'
          ELSE 'FAIL: empty value was not filled or existing non-empty value changed'
        END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('4 fill-only merge', 'FAIL: ' || v_error);
  END;

  -- 5. Repeating the identical merge is a no-op for filled_columns.
  BEGIN
    IF v_merge_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('5 repeated merge no-op', 'SKIPPED: no qualifying merge target');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_merge_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.merge_linked_student_sensitive_data(
        v_merge_service_id,
        v_merge_membership_id,
        pg_catalog.jsonb_build_object(
          'address', '__linked_sensitive_merge_test__',
          'father_job', '__must_not_overwrite__'
        )
      );
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '5 repeated merge no-op',
        CASE
          WHEN pg_catalog.jsonb_array_length(v_result->'filled_columns') = 0
           AND v_result->'skipped_columns' ? 'address'
           AND v_result->'skipped_columns' ? 'father_job'
          THEN 'PASS'
          ELSE 'FAIL: repeated merge filled a column or did not report existing values'
        END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('5 repeated merge no-op', 'FAIL: ' || v_error);
  END;

  -- 6. Unknown keys are silently ignored.
  BEGIN
    IF v_merge_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('6 unknown key ignored', 'SKIPPED: no qualifying merge target');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_merge_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.merge_linked_student_sensitive_data(
        v_merge_service_id,
        v_merge_membership_id,
        pg_catalog.jsonb_build_object('__unknown_confidential_key__', 'must be ignored')
      );
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '6 unknown key ignored',
        CASE
          WHEN pg_catalog.jsonb_array_length(v_result->'filled_columns') = 0
           AND pg_catalog.jsonb_array_length(v_result->'skipped_columns') = 0
          THEN 'PASS'
          ELSE 'FAIL: unknown key affected the merge result'
        END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('6 unknown key ignored', 'FAIL: ' || v_error);
  END;

  -- 7. A caller with no membership/service/class access is rejected by the RPC.
  BEGIN
    IF v_merge_student_id IS NULL OR v_merge_unauthorized_actor IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('7 unauthorized merge rejected', 'SKIPPED: no qualifying unrelated active servant or merge target');
    ELSE
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub', v_merge_unauthorized_actor, 'role', 'authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_rejected := false;
      BEGIN
        PERFORM public.merge_linked_student_sensitive_data(
          v_merge_service_id,
          v_merge_membership_id,
          pg_catalog.jsonb_build_object('address', '__unauthorized_attempt__')
        );
      EXCEPTION WHEN insufficient_privilege THEN
        v_rejected := true;
      END;
      EXECUTE 'RESET ROLE';

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '7 unauthorized merge rejected',
        CASE WHEN v_rejected THEN 'PASS'
             ELSE 'FAIL: unauthorized caller was not rejected with insufficient_privilege' END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('7 unauthorized merge rejected', 'FAIL: ' || v_error);
  END;

  -- 8. Audit log stores column names only, never confidential values.
  BEGIN
    IF v_merge_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('8 metadata-only merge log', 'SKIPPED: no qualifying merge target');
    ELSE
      SELECT l.filled_columns
      INTO v_log_columns
      FROM public.student_sensitive_data_merge_log l
      WHERE l.student_id = v_merge_student_id
        AND l.service_id = v_merge_service_id
        AND l.membership_id = v_merge_membership_id
        AND l.actor = v_merge_actor
        AND 'address' = ANY(l.filled_columns)
      ORDER BY l.created_at DESC
      LIMIT 1;

      SELECT pg_catalog.count(*)
      INTO v_bad_log_columns
      FROM information_schema.columns c
      WHERE c.table_schema = 'public'
        AND c.table_name = 'student_sensitive_data_merge_log'
        AND c.column_name NOT IN (
          'id','student_id','service_id','membership_id',
          'actor','filled_columns','created_at'
        );

      INSERT INTO _linked_sensitive_merge_results VALUES (
        '8 metadata-only merge log',
        CASE
          WHEN v_log_columns IS NOT NULL
           AND 'address' = ANY(v_log_columns)
           AND v_bad_log_columns = 0
          THEN 'PASS'
          ELSE 'FAIL: expected filled column names or found unexpected log columns'
        END
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('8 metadata-only merge log', 'FAIL: ' || v_error);
  END;

  -- 9. The identity-owning service leader retains direct SELECT and UPDATE access.
  BEGIN
    IF v_student_id IS NULL THEN
      INSERT INTO _linked_sensitive_merge_results VALUES
        ('9 identity-owner access unchanged', 'SKIPPED: no cross-service target');
    ELSE
      SELECT s.service_id
      INTO v_owner_service_id
      FROM public.students s
      WHERE s.id = v_student_id::uuid;

      SELECT sp.auth_user_id
      INTO v_owner_actor
      FROM public.servant_profiles sp
      WHERE sp.service_id = v_owner_service_id
        AND sp.role::text IN ('overall_leader', 'overall_helper')
        AND sp.account_status::text = 'active'
        AND sp.auth_user_id IS NOT NULL
      ORDER BY sp.auth_user_id
      LIMIT 1;

      IF v_owner_actor IS NULL THEN
        INSERT INTO _linked_sensitive_merge_results VALUES
          ('9 identity-owner access unchanged', 'SKIPPED: no active overall leader/helper in the identity-owning service');
      ELSE
        PERFORM pg_catalog.set_config(
          'request.jwt.claims',
          pg_catalog.jsonb_build_object('sub', v_owner_actor, 'role', 'authenticated')::text,
          true
        );
        EXECUTE 'SET LOCAL ROLE authenticated';
        SELECT pg_catalog.count(*) INTO v_visible
        FROM public.student_sensitive_data sd
        WHERE sd.student_id::text = v_student_id;

        UPDATE public.student_sensitive_data
        SET updated_at = updated_at
        WHERE student_id::text = v_student_id;
        GET DIAGNOSTICS v_updated = ROW_COUNT;
        EXECUTE 'RESET ROLE';

        INSERT INTO _linked_sensitive_merge_results VALUES (
          '9 identity-owner access unchanged',
          CASE WHEN v_visible = 1 AND v_updated = 1 THEN 'PASS'
               ELSE 'FAIL: identity-owning service leader lost existing direct SELECT/UPDATE access' END
        );
      END IF;
    END IF;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    EXECUTE 'RESET ROLE';
    INSERT INTO _linked_sensitive_merge_results VALUES
      ('9 identity-owner access unchanged', 'FAIL: ' || v_error);
  END;
END;
$runner$;

SELECT check_name, result
FROM _linked_sensitive_merge_results
ORDER BY check_name;

ROLLBACK;
