-- Points Store Phase 5 analytics regression tests.
-- Run on a disposable local Supabase database after applying:
--   20261215090000_points_store_core.sql
--   20261215100000_points_store_pos.sql
--   20261215110000_points_store_analytics.sql
-- This script rolls back every fixture.

BEGIN;

CREATE TEMP TABLE points_analytics_test_ids AS
SELECT
  gen_random_uuid() AS service_a,
  gen_random_uuid() AS service_b,
  gen_random_uuid() AS service_c,
  gen_random_uuid() AS student_a,
  gen_random_uuid() AS student_b,
  gen_random_uuid() AS student_c,
  gen_random_uuid() AS student_d,
  gen_random_uuid() AS student_e,
  gen_random_uuid() AS student_f,
  gen_random_uuid() AS admin_a,
  gen_random_uuid() AS admin_b,
  gen_random_uuid() AS admin_c,
  gen_random_uuid() AS class_servant,
  gen_random_uuid() AS pos_operator,
  gen_random_uuid() AS stage_a,
  gen_random_uuid() AS class_a,
  gen_random_uuid() AS membership_a,
  gen_random_uuid() AS membership_b,
  gen_random_uuid() AS membership_c,
  gen_random_uuid() AS membership_d,
  gen_random_uuid() AS membership_e,
  gen_random_uuid() AS membership_f,
  gen_random_uuid() AS initial_season,
  gen_random_uuid() AS earn_source_a,
  gen_random_uuid() AS earn_source_b,
  gen_random_uuid() AS earn_source_c,
  gen_random_uuid() AS spend_source_a,
  gen_random_uuid() AS refund_source_a,
  gen_random_uuid() AS operation_a,
  gen_random_uuid() AS operation_b,
  gen_random_uuid() AS operation_c,
  gen_random_uuid() AS operation_d,
  gen_random_uuid() AS operation_e,
  gen_random_uuid() AS operation_f,
  gen_random_uuid() AS operation_g;

INSERT INTO public.services (id, name, church_name, meeting_start_time)
SELECT service_a, 'Analytics Service A', 'Test Church', '15:00'::time FROM points_analytics_test_ids
UNION ALL
SELECT service_b, 'Analytics Service B', 'Test Church', '16:00'::time FROM points_analytics_test_ids
UNION ALL
SELECT service_c, 'Analytics Service C', 'Test Church', '17:00'::time FROM points_analytics_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated',
       id::text || '@analytics.invalid', '', pg_catalog.now(),
       '{}'::jsonb, '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
FROM (
  SELECT admin_a AS id FROM points_analytics_test_ids
  UNION ALL SELECT admin_b FROM points_analytics_test_ids
  UNION ALL SELECT admin_c FROM points_analytics_test_ids
  UNION ALL SELECT class_servant FROM points_analytics_test_ids
  UNION ALL SELECT pos_operator FROM points_analytics_test_ids
) actors;

INSERT INTO public.stages (id, service_id, name)
SELECT stage_a, service_a, 'Analytics Stage' FROM points_analytics_test_ids;

INSERT INTO public.classes (id, stage_id, service_id, name)
SELECT class_a, stage_a, service_a, 'Analytics Class' FROM points_analytics_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT admin_a, service_a, 'Analytics Admin A', '01000003001', DATE '1980-01-01',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_analytics_test_ids
UNION ALL
SELECT admin_b, service_b, 'Analytics Admin B', '01000003002', DATE '1980-01-02',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_analytics_test_ids
UNION ALL
SELECT admin_c, service_c, 'Analytics Admin C', '01000003005', DATE '1980-01-03',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_analytics_test_ids
UNION ALL
SELECT class_servant, service_a, 'Analytics Class Servant', '01000003003', DATE '1990-01-01',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, stage_a, class_a
FROM points_analytics_test_ids
UNION ALL
SELECT pos_operator, service_a, 'Analytics POS Operator', '01000003004', DATE '1990-01-02',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, stage_a, class_a
FROM points_analytics_test_ids;

INSERT INTO public.students (
  id, service_id, name, current_class_id, approval_status,
  birth_date, school, grade, enrollment_at, is_deacon
)
SELECT student_a, service_a, 'Analytics Student A', class_a,
       'approved'::public.student_approval_status,
       DATE '2012-01-01', 'Test School', '5', pg_catalog.now(), false
FROM points_analytics_test_ids
UNION ALL
SELECT student_b, service_a, 'Analytics Student B', class_a,
       'approved'::public.student_approval_status,
       DATE '2012-02-01', 'Test School', '5', pg_catalog.now(), false
FROM points_analytics_test_ids
UNION ALL
SELECT student_c, service_a, 'Analytics Student C', class_a,
       'approved'::public.student_approval_status,
       DATE '2012-03-01', 'Test School', '5', pg_catalog.now(), false
FROM points_analytics_test_ids
UNION ALL
SELECT student_d, service_b, 'Analytics Student D', NULL,
       'approved'::public.student_approval_status,
       DATE '2012-04-01', 'Test School', '6', pg_catalog.now(), false
FROM points_analytics_test_ids
UNION ALL
SELECT student_e, service_c, 'Analytics Student E', NULL,
       'approved'::public.student_approval_status,
       DATE '2012-05-01', 'Test School', '6', pg_catalog.now(), false
FROM points_analytics_test_ids
UNION ALL
SELECT student_f, service_b, 'Analytics Student F', NULL,
       'approved'::public.student_approval_status,
       DATE '2012-06-01', 'Test School', '6', pg_catalog.now(), false
FROM points_analytics_test_ids;

INSERT INTO public.service_students (
  id, student_id, service_id, class_id, status, enrollment_date,
  school, grade, is_deacon
)
SELECT membership_a, student_a, service_a, class_a, 'active', pg_catalog.now(),
       'Test School', '5', false FROM points_analytics_test_ids
UNION ALL
SELECT membership_b, student_b, service_a, class_a, 'active', pg_catalog.now(),
       'Test School', '5', false FROM points_analytics_test_ids
UNION ALL
SELECT membership_c, student_c, service_a, class_a, 'active', pg_catalog.now(),
       'Test School', '5', false FROM points_analytics_test_ids
UNION ALL
SELECT membership_d, student_d, service_b, NULL, 'active', pg_catalog.now(),
       'Test School', '6', false FROM points_analytics_test_ids
UNION ALL
SELECT membership_e, student_e, service_c, NULL, 'active', pg_catalog.now(),
       'Test School', '6', false FROM points_analytics_test_ids
UNION ALL
SELECT membership_f, student_f, service_b, NULL, 'active', pg_catalog.now(),
       'Test School', '6', false FROM points_analytics_test_ids;

-- Student A: earned 100 - 10 adjustment; spent 20 - 5 refund.
-- Student B: earned 40; spent 10. Student C is deliberately zero-point.
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description, performed_by, created_at
)
SELECT p.service_a, p.membership_a, ps.id, 'earn', 100,
       'analytics_test_earn', p.earn_source_a, p.operation_a, 'A earn',
       p.admin_a, pg_catalog.now() - interval '3 weeks'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_a, ps.id, 'adjustment', -10,
       NULL, NULL, p.operation_b, 'A signed correction',
       p.admin_a, pg_catalog.now() - interval '2 weeks'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_a, ps.id, 'spend', 20,
       NULL, NULL, p.operation_c, 'A spend',
       p.admin_a, pg_catalog.now() - interval '1 week'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_a, ps.id, 'refund', 5,
       'points_spend_refund', p.spend_source_a, p.operation_d, 'A refund',
       p.admin_a, pg_catalog.now() - interval '6 days'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_b, ps.id, 'earn', 40,
       'analytics_test_earn', p.earn_source_b, p.operation_e, 'B earn',
       p.admin_a, pg_catalog.now() - interval '2 weeks'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_b, ps.id, 'spend', 10,
       NULL, NULL, p.operation_f, 'B spend',
       p.admin_a, pg_catalog.now() - interval '4 days'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL;

UPDATE points_analytics_test_ids
SET initial_season = (
  SELECT ps.id FROM public.points_seasons ps
  WHERE ps.service_id = (SELECT service_a FROM points_analytics_test_ids)
    AND ps.ended_at IS NULL
);

-- A POS capability does not grant leadership analytics.
INSERT INTO public.points_store_operators(service_id, user_id, granted_by)
SELECT service_a, pos_operator, admin_a FROM points_analytics_test_ids;

-- Authorized leadership can read season metadata and analytics.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_a::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);

DO $authorized_analytics$
DECLARE
  v_seasons integer;
  v_result jsonb;
  v_summary jsonb;
  v_histogram_count bigint;
BEGIN
  SELECT pg_catalog.count(*) INTO v_seasons
  FROM public.get_points_seasons((SELECT service_a FROM points_analytics_test_ids));
  IF v_seasons <> 1 THEN
    RAISE EXCEPTION 'expected one current season, got %', v_seasons;
  END IF;

  v_result := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
  );
  v_summary := v_result -> 'summary';

  IF (v_summary ->> 'members_count')::integer <> 3
     OR (v_summary ->> 'total')::numeric <> 130
     OR (v_summary ->> 'mean')::numeric <> 43.3
     OR (v_summary ->> 'median')::numeric <> 40
     OR (v_summary ->> 'min')::numeric <> 0
     OR (v_summary ->> 'max')::numeric <> 90
     OR (v_summary ->> 'range')::numeric <> 90
     OR (v_summary ->> 'q1')::numeric <> 20
     OR (v_summary ->> 'q3')::numeric <> 65 THEN
    RAISE EXCEPTION 'unexpected earned analytics summary: %', v_summary;
  END IF;

  SELECT pg_catalog.sum((bucket ->> 'count')::bigint)
  INTO v_histogram_count
  FROM pg_catalog.jsonb_array_elements(v_result -> 'histogram' -> 'buckets') bucket;
  IF v_histogram_count <> 3 THEN
    RAISE EXCEPTION 'histogram count %, expected all 3 active memberships', v_histogram_count;
  END IF;

  v_result := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'spent', NULL, false
  );
  v_summary := v_result -> 'summary';
  IF (v_summary ->> 'total')::numeric <> 25
     OR (v_summary ->> 'mean')::numeric <> 8.3
     OR (v_summary ->> 'median')::numeric <> 10
     OR (v_summary ->> 'min')::numeric <> 0
     OR (v_summary ->> 'max')::numeric <> 15
     OR (v_summary ->> 'range')::numeric <> 15 THEN
    RAISE EXCEPTION 'unexpected spent analytics summary: %', v_summary;
  END IF;

  v_result := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'balance', NULL, false
  );
  v_summary := v_result -> 'summary';
  IF (v_summary ->> 'positive_balance_members_count')::integer <> 2
     OR (v_summary ->> 'total')::numeric <> 105
     OR (v_summary ->> 'mean')::numeric <> 35
     OR (v_summary ->> 'median')::numeric <> 30
     OR (v_summary ->> 'min')::numeric <> 0
     OR (v_summary ->> 'max')::numeric <> 75
     OR (v_summary ->> 'range')::numeric <> 75 THEN
    RAISE EXCEPTION 'unexpected balance analytics summary: %', v_summary;
  END IF;

  v_result := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
  );
  IF pg_catalog.jsonb_array_length(v_result -> 'weekly_series') = 0
     OR pg_catalog.jsonb_array_length(v_result -> 'top_students') <> 2 THEN
    RAISE EXCEPTION 'weekly series or top students missing: %', v_result;
  END IF;

  IF (v_result -> 'scope' ->> 'season_id')::uuid
       IS DISTINCT FROM (SELECT initial_season FROM points_analytics_test_ids) THEN
    RAISE EXCEPTION 'current season scope was not returned';
  END IF;
  IF v_result::text LIKE '%' ||
       (SELECT student_a::text FROM points_analytics_test_ids) || '%' THEN
    RAISE EXCEPTION 'analytics output exposed a student UUID';
  END IF;
END;
$authorized_analytics$;

-- Seed a one-member non-zero population as the database owner.
RESET ROLE;
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description, performed_by
)
SELECT service_c, membership_e, ps.id, 'earn', 25,
       'analytics_test_single', gen_random_uuid(), operation_g,
       'Single value population', admin_c
FROM points_analytics_test_ids p
JOIN public.points_seasons ps
  ON ps.service_id = p.service_c AND ps.ended_at IS NULL;

-- Use the administrator belonging to service C to read its analytics.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_c::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_c::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);

-- A one-member non-zero population uses one bucket without division.
DO $single_value_population$
DECLARE
  v_result jsonb;
  v_buckets jsonb;
BEGIN
  v_result := public.get_points_analytics(
    (SELECT service_c FROM points_analytics_test_ids), 'earned', NULL, false
  );
  v_buckets := v_result -> 'histogram' -> 'buckets';
  IF (v_result -> 'summary' ->> 'members_count')::integer <> 1
     OR (v_result -> 'summary' ->> 'min')::numeric <> 25
     OR (v_result -> 'summary' ->> 'max')::numeric <> 25
     OR pg_catalog.jsonb_array_length(v_buckets) <> 1
     OR (v_buckets -> 0 ->> 'count')::integer <> 1 THEN
    RAISE EXCEPTION 'single-value population was not handled: %', v_result;
  END IF;
END;
$single_value_population$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_b::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_b::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);

-- A multi-member, all-zero service is a valid population and produces one bucket.
DO $all_zero_population$
DECLARE
  v_result jsonb;
  v_buckets jsonb;
BEGIN
  v_result := public.get_points_analytics(
    (SELECT service_b FROM points_analytics_test_ids), 'balance', NULL, false
  );
  v_buckets := v_result -> 'histogram' -> 'buckets';
  IF (v_result -> 'summary' ->> 'members_count')::integer <> 2
     OR (v_result -> 'summary' ->> 'mean')::numeric <> 0
     OR (v_result -> 'summary' ->> 'median')::numeric <> 0
     OR pg_catalog.jsonb_array_length(v_buckets) <> 1
     OR (v_buckets -> 0 ->> 'count')::integer <> 2 THEN
    RAISE EXCEPTION 'all-zero population was not handled: %', v_result;
  END IF;
END;
$all_zero_population$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_a::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);

DO $balance_all_seasons$
BEGIN
  BEGIN
    PERFORM public.get_points_analytics(
      (SELECT service_a FROM points_analytics_test_ids), 'balance', NULL, true
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_balance_all_seasons_accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_balance_all_seasons_accepted'
       OR SQLERRM <> 'points_analytics_balance_all_seasons_not_allowed' THEN
      RAISE;
    END IF;
  END;
END;
$balance_all_seasons$;
RESET ROLE;

-- Class servants and POS operators are denied, despite their class/POS capabilities.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT class_servant::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT class_servant::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);
DO $class_servant_denied$
BEGIN
  BEGIN
    PERFORM public.get_points_seasons((SELECT service_a FROM points_analytics_test_ids));
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_class_servant_read_seasons';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_class_servant_read_seasons'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.get_points_analytics(
      (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_class_servant_read_analytics';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_class_servant_read_analytics'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
END;
$class_servant_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT pos_operator::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT pos_operator::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);
DO $pos_operator_denied$
BEGIN
  BEGIN
    PERFORM public.get_points_seasons((SELECT service_a FROM points_analytics_test_ids));
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_pos_operator_read_seasons';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_pos_operator_read_seasons'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.get_points_analytics(
      (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_pos_operator_read_analytics';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_pos_operator_read_analytics'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
END;
$pos_operator_denied$;
RESET ROLE;

-- An overall admin for service B cannot query service A.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_b::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_b::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);
DO $wrong_service_admin_denied$
BEGIN
  BEGIN
    PERFORM public.get_points_seasons((SELECT service_a FROM points_analytics_test_ids));
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service_seasons';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_wrong_service_seasons'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.get_points_analytics(
      (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service_analytics';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_wrong_service_analytics'
       OR SQLERRM <> 'points_analytics_access_denied' THEN RAISE; END IF;
  END;
END;
$wrong_service_admin_denied$;
RESET ROLE;

-- Closing the first season and opening another resets the current-season view.
UPDATE public.points_seasons
SET ended_at = pg_catalog.clock_timestamp()
WHERE id = (SELECT initial_season FROM points_analytics_test_ids);

INSERT INTO public.points_seasons(service_id, started_at, started_by)
SELECT service_a, pg_catalog.clock_timestamp(), admin_a
FROM points_analytics_test_ids;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_a::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);
DO $season_reset$
DECLARE
  v_current jsonb;
  v_all jsonb;
BEGIN
  v_current := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, false
  );
  v_all := public.get_points_analytics(
    (SELECT service_a FROM points_analytics_test_ids), 'earned', NULL, true
  );

  IF (v_current -> 'summary' ->> 'total')::numeric <> 0
     OR (v_all -> 'summary' ->> 'total')::numeric <> 130 THEN
    RAISE EXCEPTION 'season reset scope incorrect; current %, all %',
      v_current -> 'summary', v_all -> 'summary';
  END IF;
END;
$season_reset$;

RESET ROLE;

-- 22:30 UTC on Sunday is 00:30 Monday in Cairo (standard time).
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description, performed_by, created_at
)
SELECT p.service_c, p.membership_e, ps.id, 'earn', 7,
       'analytics_test_cairo_week', pg_catalog.gen_random_uuid(),
       pg_catalog.gen_random_uuid(), 'Cairo week boundary', p.admin_c,
       TIMESTAMPTZ '2026-12-13 22:30:00+00'
FROM points_analytics_test_ids p
JOIN public.points_seasons ps
  ON ps.service_id = p.service_c AND ps.ended_at IS NULL;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_c::text FROM points_analytics_test_ids), true);
SELECT set_config('request.jwt.claims',
  pg_catalog.jsonb_build_object('sub', (SELECT admin_c::text FROM points_analytics_test_ids),
                                'role', 'authenticated')::text, true);
DO $cairo_week_boundary$
DECLARE v_result jsonb;
BEGIN
  v_result := public.get_points_analytics(
    (SELECT service_c FROM points_analytics_test_ids), 'earned', NULL, false
  );
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_array_elements(v_result -> 'weekly_series') week
    WHERE week ->> 'week_start' = '2026-12-14'
  ) THEN
    RAISE EXCEPTION 'weekly series did not use Africa/Cairo week boundary: %',
      v_result -> 'weekly_series';
  END IF;
END;
$cairo_week_boundary$;

RESET ROLE;
ROLLBACK;
