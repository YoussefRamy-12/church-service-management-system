-- Rollback for 20261221110000_sibling_safe_student_matching.sql
-- Restores the exact prior v1/v2 function definitions from their source migrations.
-- No tables, indexes, triggers, policies, or registration RPCs are changed here.

BEGIN;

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
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_required' USING ERRCODE = '42501';
  END IF;

  v_name := private.normalize_ar_name(p_name);
  IF v_name IS NULL OR pg_catalog.char_length(v_name) < 3 THEN
    RETURN;
  END IF;

  RETURN QUERY
  WITH search_input AS (
    SELECT v_name AS normalized_name,
           private.normalize_phone(p_phone) AS normalized_phone
  ),
  scored AS (
    SELECT
      s.id AS candidate_id,
      s.name AS candidate_name,
      CASE
        WHEN s.birth_date IS NULL THEN NULL
        ELSE pg_catalog.date_part(
          'year',
          pg_catalog.age(CURRENT_DATE, s.birth_date)
        )::integer
      END AS candidate_age,
      COALESCE(
        pg_catalog.array_agg(DISTINCT sv.name ORDER BY sv.name)
          FILTER (WHERE sv.id IS NOT NULL),
        ARRAY[]::text[]
      ) AS candidate_services,
      COALESCE(
        pg_catalog.bool_or(ss.service_id = p_service_id),
        false
      ) AS in_requested_service,
      extensions.similarity(s.normalized_name, i.normalized_name) AS name_similarity,
      (s.birth_date = p_birth_date AND p_birth_date IS NOT NULL) AS birth_match,
      (
        i.normalized_phone IS NOT NULL
        AND private.normalize_phone(s.phone) = i.normalized_phone
      ) AS phone_match
    FROM public.students AS s
    CROSS JOIN search_input AS i
    LEFT JOIN public.service_students AS ss
      ON ss.student_id = s.id
     AND ss.status <> 'rejected'
    LEFT JOIN public.services AS sv
      ON sv.id = ss.service_id
    WHERE s.normalized_name OPERATOR(extensions.%) i.normalized_name
    GROUP BY s.id, s.name, s.birth_date, i.normalized_name, i.normalized_phone
  )
  SELECT
    scored.candidate_id,
    scored.candidate_name,
    scored.candidate_age,
    scored.candidate_services,
    scored.in_requested_service,
    pg_catalog.round(
      (
        100.0 * (
          0.65 * scored.name_similarity
          + 0.20 * CASE WHEN scored.birth_match THEN 1.0 ELSE 0.0 END
          + 0.15 * CASE WHEN scored.phone_match THEN 1.0 ELSE 0.0 END
        )
      )::numeric,
      1
    )
  FROM scored
  ORDER BY 6 DESC, scored.candidate_id
  LIMIT 10;
END;
$function$;

REVOKE ALL ON FUNCTION public.find_student_candidates(uuid, text, date, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_student_candidates(uuid, text, date, text)
  TO authenticated;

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

DROP FUNCTION IF EXISTS private.score_student_match(text,text,date,date,text,text);
DROP FUNCTION IF EXISTS private.student_first_name_token(text);

COMMIT;
