-- Sibling-safe student identity matching.
-- Additive only: no table, index, trigger, policy, or registration RPC changes.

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
