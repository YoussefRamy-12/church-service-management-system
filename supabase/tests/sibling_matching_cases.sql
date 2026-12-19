-- Sibling-safe matching regression cases.
-- Run with a SQL client that displays the result set, then verify all rows are PASS.
-- This script is intentionally self-contained and leaves no database changes.
BEGIN;

WITH cases AS (
  SELECT
    'brother and sister: same family, phone and twin birth date'::text AS case_name,
    private.normalize_ar_name('مينا جرجس فايز حنا') AS candidate_name,
    private.normalize_ar_name('مارينا جرجس فايز حنا') AS input_name,
    DATE '2015-04-12' AS candidate_birth,
    DATE '2015-04-12' AS input_birth,
    private.normalize_phone('01012345678') AS candidate_phone,
    private.normalize_phone('01012345678') AS input_phone,
    'none'::text AS expected_strength,
    'first names differ; shared family fields must not create a candidate'::text AS reason
  UNION ALL
  SELECT
    'brother and sister: same family and phone, different birth dates',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مارينا جرجس فايز حنا'),
    DATE '2015-04-12',
    DATE '2016-08-03',
    private.normalize_phone('01012345678'),
    private.normalize_phone('01012345678'),
    'none',
    'first names differ even though the phone is shared'
  UNION ALL
  SELECT
    'identical name with matching birth date',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    DATE '2015-04-12',
    DATE '2015-04-12',
    private.normalize_phone('01011112222'),
    private.normalize_phone('01099998888'),
    'strong',
    'exact normalized name plus matching birth date scores 95'
  UNION ALL
  SELECT
    'identical name with phone only',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    NULL::date,
    NULL::date,
    private.normalize_phone('01012345678'),
    private.normalize_phone('01012345678'),
    'probable',
    'formula yields 75 (70 name + 5 phone), so it cannot meet strong >= 80'
  UNION ALL
  SELECT
    'first-name spelling variant: hamza/alef and ta marbuta/ha',
    private.normalize_ar_name('آمنة فؤاد جرجس'),
    private.normalize_ar_name('امنه فواد جرجس'),
    DATE '2014-09-21',
    DATE '2014-09-21',
    private.normalize_phone('01011112222'),
    private.normalize_phone('01099998888'),
    'spelling_variant',
    'the spelling variant stays a candidate and is surfaced for a leader decision'
  UNION ALL
  SELECT
    'same first name, different father and grandfather, same phone',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مينا بطرس سامي عوض'),
    NULL::date,
    NULL::date,
    private.normalize_phone('01012345678'),
    private.normalize_phone('01012345678'),
    'not_strong',
    'phone contributes only five points and cannot make this strong'
  UNION ALL
  SELECT
    'exact full name with no birth date or phone match',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    NULL::date,
    NULL::date,
    private.normalize_phone('01011112222'),
    private.normalize_phone('01099998888'),
    'probable',
    'exact name scores 70 and is probable without corroborating fields'
  UNION ALL
  SELECT
    'different first names with all other fields equal',
    private.normalize_ar_name('مينا جرجس فايز حنا'),
    private.normalize_ar_name('مارينا جرجس فايز حنا'),
    DATE '2015-04-12',
    DATE '2015-04-12',
    private.normalize_phone('01012345678'),
    private.normalize_phone('01012345678'),
    'none',
    'first-name gate overrides matching birth date and phone'
),
scored AS (
  SELECT
    c.*,
    m.first_name_matches,
    m.name_similarity,
    m.birth_date_matches,
    m.phone_matches,
    m.score,
    m.match_strength
  FROM cases AS c
  CROSS JOIN LATERAL private.score_student_match(
    c.candidate_name,
    c.input_name,
    c.candidate_birth,
    c.input_birth,
    c.candidate_phone,
    c.input_phone
  ) AS m
)
SELECT
  CASE
    WHEN expected_strength = 'not_strong'
      AND first_name_matches
      AND match_strength <> 'strong'
      THEN 'PASS'
    WHEN expected_strength = 'spelling_variant'
      AND first_name_matches
      AND match_strength IN ('strong', 'probable')
      AND score >= 60
      THEN 'PASS'
    WHEN expected_strength NOT IN ('not_strong', 'spelling_variant')
      AND match_strength = expected_strength
      AND (
        expected_strength <> 'none'
        OR (NOT first_name_matches AND score = 0)
      )
      THEN 'PASS'
    ELSE 'FAIL'
  END AS result,
  case_name,
  match_strength AS actual_strength,
  expected_strength,
  score,
  first_name_matches,
  reason
FROM scored
ORDER BY case_name;

ROLLBACK;
