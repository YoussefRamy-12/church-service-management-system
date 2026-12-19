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
