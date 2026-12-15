-- Phase 7 points season reset authorization and ledger-integrity tests.
-- Run after the points core, POS, analytics, cards, and season-reset migrations.
-- Fixtures are rolled back; this file does not apply migrations.

BEGIN;

CREATE TEMP TABLE points_reset_test_ids AS
SELECT
  gen_random_uuid() AS service_a,
  gen_random_uuid() AS service_b,
  gen_random_uuid() AS super_admin,
  gen_random_uuid() AS overall_leader,
  gen_random_uuid() AS overall_helper,
  gen_random_uuid() AS class_servant,
  gen_random_uuid() AS stage_leader,
  gen_random_uuid() AS inactive_servant,
  gen_random_uuid() AS other_service_admin,
  gen_random_uuid() AS random_user,
  gen_random_uuid() AS student_a,
  gen_random_uuid() AS student_b,
  gen_random_uuid() AS membership_a,
  gen_random_uuid() AS membership_b,
  gen_random_uuid() AS earn_source_a,
  gen_random_uuid() AS earn_source_b,
  gen_random_uuid() AS operation_a,
  gen_random_uuid() AS operation_b,
  gen_random_uuid() AS operation_c,
  gen_random_uuid() AS stage_a,
  gen_random_uuid() AS stage_b,
  gen_random_uuid() AS class_a,
  gen_random_uuid() AS class_b;

INSERT INTO public.services(id, name, church_name, meeting_start_time)
SELECT service_a, 'Reset Test Service A', 'Test Church', '15:00'::time FROM points_reset_test_ids
UNION ALL
SELECT service_b, 'Reset Test Service B', 'Test Church', '16:00'::time FROM points_reset_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated', id::text || '@reset.invalid', '',
       pg_catalog.now(), '{}'::jsonb, '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
FROM (
  SELECT super_admin AS id FROM points_reset_test_ids
  UNION ALL SELECT overall_leader FROM points_reset_test_ids
  UNION ALL SELECT overall_helper FROM points_reset_test_ids
  UNION ALL SELECT class_servant FROM points_reset_test_ids
  UNION ALL SELECT stage_leader FROM points_reset_test_ids
  UNION ALL SELECT inactive_servant FROM points_reset_test_ids
  UNION ALL SELECT other_service_admin FROM points_reset_test_ids
  UNION ALL SELECT random_user FROM points_reset_test_ids
) actors;

INSERT INTO public.system_administrators(auth_user_id, status)
SELECT super_admin, 'active' FROM points_reset_test_ids;

INSERT INTO public.stages(id, service_id, name)
SELECT stage_a, service_a, 'Reset Stage A' FROM points_reset_test_ids
UNION ALL SELECT stage_b, service_b, 'Reset Stage B' FROM points_reset_test_ids;
INSERT INTO public.classes(id, stage_id, service_id, name)
SELECT class_a, stage_a, service_a, 'Reset Class A' FROM points_reset_test_ids
UNION ALL SELECT class_b, stage_b, service_b, 'Reset Class B' FROM points_reset_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT overall_leader, service_a, 'Reset Overall Leader', '01000005101',
       DATE '1980-01-01', 'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_reset_test_ids
UNION ALL
SELECT overall_helper, service_a, 'Reset Overall Helper', '01000005102',
       DATE '1980-01-02', 'عمل', 'overall_helper'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_reset_test_ids
UNION ALL
SELECT class_servant, service_a, 'Reset Class Servant', '01000005103',
       DATE '1990-01-01', 'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, stage_a, class_a
FROM points_reset_test_ids
UNION ALL
SELECT stage_leader, service_a, 'Reset Stage Leader', '01000005104',
       DATE '1985-01-01', 'عمل', 'stage_leader'::public.servant_role,
       'active'::public.servant_account_status, stage_a, NULL
FROM points_reset_test_ids
UNION ALL
SELECT inactive_servant, service_a, 'Reset Inactive Leader', '01000005105',
       DATE '1980-01-05', 'عمل', 'overall_leader'::public.servant_role,
       'inactive'::public.servant_account_status, NULL, NULL
FROM points_reset_test_ids
UNION ALL
SELECT other_service_admin, service_b, 'Reset Other Service Leader', '01000005106',
       DATE '1980-01-06', 'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_reset_test_ids;

INSERT INTO public.students(id, service_id, name, current_class_id, approval_status)
SELECT student_a, service_a, 'Reset Student A', class_a,
       'approved'::public.student_approval_status FROM points_reset_test_ids
UNION ALL
SELECT student_b, service_a, 'Reset Student B', class_a,
       'approved'::public.student_approval_status FROM points_reset_test_ids;

INSERT INTO public.service_students(id, student_id, service_id, class_id, status)
SELECT membership_a, student_a, service_a, class_a, 'active' FROM points_reset_test_ids
UNION ALL
SELECT membership_b, student_b, service_a, class_a, 'active' FROM points_reset_test_ids;

-- Student A: 100 earned - 20 spent = 80 outstanding.
-- Student B: 30 earned. Total cleared = 110 across two students.
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description, performed_by
)
SELECT p.service_a, p.membership_a, ps.id, 'earn', 100,
       'reset_test_earn', p.earn_source_a, p.operation_a, 'Reset test earn A', p.overall_leader
FROM points_reset_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_a, ps.id, 'spend', 20,
       NULL, NULL, p.operation_b, 'Reset test spend A', p.overall_leader
FROM points_reset_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_a, p.membership_b, ps.id, 'earn', 30,
       'reset_test_earn', p.earn_source_b, p.operation_c, 'Reset test earn B', p.overall_leader
FROM points_reset_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL;

CREATE TEMP TABLE points_reset_before AS
SELECT id, service_id, service_student_id, season_id, transaction_type, points
FROM public.points_transactions
WHERE service_id = (SELECT service_a FROM points_reset_test_ids);

-- Exercise the RPC as service_role. Authorization is based exclusively on p_actor.
SET LOCAL ROLE service_role;
DO $authorized$
DECLARE
  v_result record;
  v_old_season uuid;
BEGIN
  SELECT id INTO v_old_season FROM public.points_seasons
  WHERE service_id = (SELECT service_a FROM points_reset_test_ids)
    AND ended_at IS NULL;

  SELECT * INTO v_result
  FROM public.reset_points_season_for_actor(
    (SELECT service_a FROM points_reset_test_ids),
    (SELECT overall_leader FROM points_reset_test_ids)
  );

  IF v_result.students_with_balance <> 2 OR v_result.points_cleared <> 110 THEN
    RAISE EXCEPTION 'incorrect reset totals: %', v_result;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.points_seasons
    WHERE id = v_old_season AND ended_at IS NOT NULL
      AND ended_by = (SELECT overall_leader FROM points_reset_test_ids)
  ) THEN
    RAISE EXCEPTION 'old season was not closed by actor';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.points_seasons
    WHERE id = v_result.new_season_id
      AND service_id = (SELECT service_a FROM points_reset_test_ids)
      AND ended_at IS NULL
      AND started_by = (SELECT overall_leader FROM points_reset_test_ids)
  ) THEN
    RAISE EXCEPTION 'new season was not opened by actor';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.points_season_resets
    WHERE closed_season_id = v_old_season
      AND new_season_id = v_result.new_season_id
      AND performed_by = (SELECT overall_leader FROM points_reset_test_ids)
      AND students_with_balance = 2
      AND points_cleared = 110
      AND source = 'edge_function'
  ) THEN
    RAISE EXCEPTION 'reset audit row missing or incorrect';
  END IF;
  IF (SELECT count(*) FROM public.points_transactions
      WHERE service_id = (SELECT service_a FROM points_reset_test_ids))
     <> (SELECT count(*) FROM points_reset_before) THEN
    RAISE EXCEPTION 'ledger row count changed';
  END IF;
  IF EXISTS (
    SELECT 1 FROM points_reset_before b
    FULL JOIN public.points_transactions pt ON pt.id = b.id
    WHERE COALESCE(b.service_id, pt.service_id) =
          (SELECT service_a FROM points_reset_test_ids)
      AND (
        b.id IS NULL OR pt.id IS NULL OR
        (b.service_id, b.service_student_id, b.season_id, b.transaction_type, b.points)
        IS DISTINCT FROM
        (pt.service_id, pt.service_student_id, pt.season_id, pt.transaction_type, pt.points)
      )
  ) THEN
    RAISE EXCEPTION 'ledger rows were changed or removed';
  END IF;
END;
$authorized$;
RESET ROLE;

-- An old-season POS spend cannot be undone after its season is closed.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',
  (SELECT overall_leader::text FROM points_reset_test_ids), true);
SELECT set_config('request.jwt.claims', pg_catalog.jsonb_build_object(
  'sub', (SELECT overall_leader::text FROM points_reset_test_ids),
  'role', 'authenticated')::text, true);
DO $closed_season_spend_undo$
DECLARE
  v_spend_id uuid;
BEGIN
  SELECT pt.id INTO v_spend_id
  FROM public.points_transactions pt
  WHERE pt.operation_id = (SELECT operation_b FROM points_reset_test_ids);

  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_reset_test_ids),
      v_spend_id,
      pg_catalog.gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_closed_season_spend_undo';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'spend_season_is_closed' THEN RAISE; END IF;
  END;
END;
$closed_season_spend_undo$;
RESET ROLE;

-- A helper must be allowed to reset independently; the next season has no ledger rows.
SET LOCAL ROLE service_role;
DO $helper_allowed$
BEGIN
  PERFORM * FROM public.reset_points_season_for_actor(
    (SELECT service_a FROM points_reset_test_ids),
    (SELECT overall_helper FROM points_reset_test_ids)
  );
END;
$helper_allowed$;
RESET ROLE;

-- Super administrator is global and can reset a service without a servant profile.
SET LOCAL ROLE service_role;
DO $super_admin_allowed$
BEGIN
  PERFORM * FROM public.reset_points_season_for_actor(
    (SELECT service_a FROM points_reset_test_ids),
    (SELECT super_admin FROM points_reset_test_ids)
  );
END;
$super_admin_allowed$;
RESET ROLE;

SET LOCAL ROLE service_role;
DO $unauthorized$
DECLARE
  v_actor uuid;
BEGIN
  FOREACH v_actor IN ARRAY ARRAY[
    (SELECT class_servant FROM points_reset_test_ids),
    (SELECT stage_leader FROM points_reset_test_ids),
    (SELECT inactive_servant FROM points_reset_test_ids),
    (SELECT other_service_admin FROM points_reset_test_ids),
    (SELECT random_user FROM points_reset_test_ids)
  ] LOOP
    BEGIN
      PERFORM * FROM public.reset_points_season_for_actor(
        (SELECT service_a FROM points_reset_test_ids), v_actor
      );
      RAISE EXCEPTION 'unauthorized actor % was accepted', v_actor;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;
  END LOOP;
END;
$unauthorized$;
RESET ROLE;

DO $grants$
BEGIN
  IF has_function_privilege(
    'authenticated',
    'public.reset_points_season_for_actor(uuid,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'authenticated can execute the actor reset RPC';
  END IF;
  IF has_function_privilege(
    'anon',
    'public.reset_points_season_for_actor(uuid,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon can execute the actor reset RPC';
  END IF;
  IF NOT has_function_privilege(
    'service_role',
    'public.reset_points_season_for_actor(uuid,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'service_role cannot execute the actor reset RPC';
  END IF;
  IF has_table_privilege('authenticated', 'public.points_season_resets', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated can write reset audit rows';
  END IF;
  IF has_table_privilege('authenticated', 'public.points_reset_attempts', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated can read reset attempts';
  END IF;
END;
$grants$;

ROLLBACK;
