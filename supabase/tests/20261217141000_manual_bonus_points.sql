-- Manual Bonus Points regression tests.
-- Apply order on a disposable local Supabase database:
--   1. Apply the points-store migrations listed below.
--   2. Apply 20261216090100_service_module_feature_flags.sql.
--   3. Run 20261216091100_service_module_feature_flags.sql BEFORE applying
--      the manual-bonus migration: that Phase 1 test asserts exactly 10 feature
--      keys, so it must never be run after the bonus migration adds key 11.
--   4. Apply 20261217140000_manual_bonus_points.sql, then run this test.
-- Run on a disposable local Supabase database after applying:
--   20261215090000_points_store_core.sql
--   20261215100000_points_store_pos.sql
--   20261215110000_points_store_analytics.sql
--   20261216090100_service_module_feature_flags.sql
--   20261217140000_manual_bonus_points.sql
-- This script rolls back every fixture. It does not apply migrations.

BEGIN;

-- Capture the services that existed before this test creates its own fixtures;
-- these are the rows whose migration-time settings copy must be verified.
CREATE TEMP TABLE manual_bonus_preexisting_services AS
SELECT id AS service_id FROM public.services;

CREATE TEMP TABLE manual_bonus_test_ids AS
SELECT
  gen_random_uuid() AS service_id,
  gen_random_uuid() AS super_admin,
  gen_random_uuid() AS overall_leader,
  gen_random_uuid() AS overall_helper,
  gen_random_uuid() AS class_leader,
  gen_random_uuid() AS class_servant,
  gen_random_uuid() AS stage_leader,
  gen_random_uuid() AS stage_id,
  gen_random_uuid() AS class_a,
  gen_random_uuid() AS class_b,
  gen_random_uuid() AS student_a,
  gen_random_uuid() AS student_b,
  gen_random_uuid() AS membership_a,
  gen_random_uuid() AS membership_b,
  gen_random_uuid() AS award_operation_a,
  gen_random_uuid() AS award_operation_b,
  gen_random_uuid() AS award_operation_c,
  gen_random_uuid() AS reversal_operation_a,
  gen_random_uuid() AS closed_award_operation,
  gen_random_uuid() AS new_service_id;

GRANT SELECT, UPDATE ON manual_bonus_test_ids TO authenticated, service_role;

-- Helpers keep the JWT and complete 11-key feature payload consistent.
CREATE FUNCTION pg_temp.manual_bonus_as_actor(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $helper$
BEGIN
  PERFORM pg_catalog.set_config('request.jwt.claim.sub', p_user_id::text, true);
  PERFORM pg_catalog.set_config(
    'request.jwt.claims',
    pg_catalog.jsonb_build_object(
      'sub', p_user_id::text,
      'role', 'authenticated'
    )::text,
    true
  );
END;
$helper$;

CREATE FUNCTION pg_temp.manual_bonus_set_features(
  p_service_id uuid,
  p_bonus boolean,
  p_store boolean,
  p_notebook boolean,
  p_pos boolean,
  p_season_reset boolean
)
RETURNS void
LANGUAGE sql
AS $feature_helper$
  SELECT public.set_service_features(
    p_service_id,
    pg_catalog.jsonb_build_object(
      'attendance', true,
      'follow_up', true,
      'reports', true,
      'weekly_prep', true,
      'spiritual_notebook', p_notebook,
      'export', true,
      'graduation', true,
      'points_store', p_store,
      'pos', p_pos,
      'season_reset', p_season_reset,
      'bonus_points', p_bonus
    )
  );
$feature_helper$;

GRANT USAGE ON SCHEMA pg_temp TO authenticated;
GRANT EXECUTE ON FUNCTION pg_temp.manual_bonus_as_actor(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION pg_temp.manual_bonus_set_features(uuid, boolean, boolean, boolean, boolean, boolean) TO authenticated;

INSERT INTO public.services(id, name, church_name, meeting_start_time)
SELECT service_id, 'Manual Bonus Test Service', 'Test Church', '15:00'::time
FROM manual_bonus_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT actor_id, 'authenticated', 'authenticated',
       actor_id::text || '@manual-bonus.invalid', '', pg_catalog.now(),
       '{}'::jsonb, '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
FROM (
  SELECT super_admin AS actor_id FROM manual_bonus_test_ids
  UNION ALL SELECT overall_leader FROM manual_bonus_test_ids
  UNION ALL SELECT overall_helper FROM manual_bonus_test_ids
  UNION ALL SELECT class_leader FROM manual_bonus_test_ids
  UNION ALL SELECT class_servant FROM manual_bonus_test_ids
  UNION ALL SELECT stage_leader FROM manual_bonus_test_ids
) actors;

INSERT INTO public.system_administrators(auth_user_id, status)
SELECT super_admin, 'active' FROM manual_bonus_test_ids;

INSERT INTO public.stages(id, service_id, name)
SELECT stage_id, service_id, 'Manual Bonus Stage'
FROM manual_bonus_test_ids;

INSERT INTO public.classes(id, stage_id, service_id, name)
SELECT class_a, stage_id, service_id, 'Manual Bonus Class A'
FROM manual_bonus_test_ids
UNION ALL
SELECT class_b, stage_id, service_id, 'Manual Bonus Class B'
FROM manual_bonus_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT overall_leader, service_id, 'Manual Bonus Overall Leader',
       '01000009101', DATE '1980-01-01', 'عمل',
       'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM manual_bonus_test_ids
UNION ALL
SELECT overall_helper, service_id, 'Manual Bonus Overall Helper',
       '01000009102', DATE '1981-01-01', 'عمل',
       'overall_helper'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM manual_bonus_test_ids
UNION ALL
SELECT class_leader, service_id, 'Manual Bonus Class Leader',
       '01000009103', DATE '1990-01-01', 'عمل',
       'class_leader'::public.servant_role,
       'active'::public.servant_account_status, stage_id, class_a
FROM manual_bonus_test_ids
UNION ALL
SELECT class_servant, service_id, 'Manual Bonus Class Servant',
       '01000009104', DATE '1991-01-01', 'عمل',
       'class_servant'::public.servant_role,
       'active'::public.servant_account_status, stage_id, class_a
FROM manual_bonus_test_ids
UNION ALL
SELECT stage_leader, service_id, 'Manual Bonus Stage Leader',
       '01000009105', DATE '1989-01-01', 'عمل',
       'stage_leader'::public.servant_role,
       'active'::public.servant_account_status, stage_id, NULL
FROM manual_bonus_test_ids;

INSERT INTO public.students(
  id, service_id, name, current_class_id, approval_status,
  birth_date, school, grade, enrollment_at, is_deacon
)
SELECT student_a, service_id, 'Manual Bonus Student A', class_a,
       'approved'::public.student_approval_status,
       DATE '2012-01-01', 'Test School', '5', pg_catalog.now(), false
FROM manual_bonus_test_ids
UNION ALL
SELECT student_b, service_id, 'Manual Bonus Student B', class_b,
       'approved'::public.student_approval_status,
       DATE '2012-02-01', 'Test School', '6', pg_catalog.now(), false
FROM manual_bonus_test_ids;

INSERT INTO public.service_students(
  id, student_id, service_id, class_id, status, enrollment_date,
  school, grade, is_deacon
)
SELECT membership_a, student_a, service_id, class_a, 'active',
       pg_catalog.now(), 'Test School', '5', false
FROM manual_bonus_test_ids
UNION ALL
SELECT membership_b, student_b, service_id, class_b, 'active',
       pg_catalog.now(), 'Test School', '6', false
FROM manual_bonus_test_ids;

-- Every pre-existing service must have a settings row copied from its notebook
-- settings (or empty roles/zero when no notebook settings row exists).
DO $migration_backfill$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM manual_bonus_preexisting_services old_service
    LEFT JOIN public.bonus_points_settings bps
      ON bps.service_id = old_service.service_id
    WHERE bps.service_id IS NULL
  ) THEN
    RAISE EXCEPTION 'manual bonus settings backfill omitted an existing service';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM manual_bonus_preexisting_services old_service
    LEFT JOIN public.spiritual_notebook_settings sns
      ON sns.service_id = old_service.service_id
    JOIN public.bonus_points_settings bps
      ON bps.service_id = old_service.service_id
    WHERE bps.bonus_roles IS DISTINCT FROM
          COALESCE(sns.bonus_roles, ARRAY[]::public.servant_role[])
       OR bps.max_bonus_points IS DISTINCT FROM
          COALESCE(sns.max_bonus_points, 0)
  ) THEN
    RAISE EXCEPTION 'manual bonus settings did not copy notebook roles/maximum for existing services';
  END IF;

  IF EXISTS (
    SELECT s.id
    FROM public.services s
    LEFT JOIN public.service_features sf
      ON sf.service_id = s.id AND sf.feature_key = 'bonus_points'
    WHERE sf.service_id IS NULL OR NOT sf.enabled
  ) THEN
    RAISE EXCEPTION 'bonus_points was not backfilled enabled for every existing service';
  END IF;
END;
$migration_backfill$;

-- New services use the independent safe default: class_leader allowed, max 0.
DO $new_service_seed$
DECLARE
  v_service_id uuid := (SELECT service_id FROM manual_bonus_test_ids);
  v_roles public.servant_role[];
  v_max integer;
BEGIN
  SELECT bonus_roles, max_bonus_points INTO v_roles, v_max
  FROM public.bonus_points_settings WHERE service_id = v_service_id;
  IF v_roles IS DISTINCT FROM ARRAY['class_leader'::public.servant_role]
     OR v_max <> 0 THEN
    RAISE EXCEPTION 'new service bonus settings default must be class_leader / zero';
  END IF;
END;
$new_service_seed$;

-- The notebook settings are deliberately made distinct from the manual bonus
-- settings. Updating one module must never mutate the other module's settings.
INSERT INTO public.spiritual_notebook_settings(
  service_id, bonus_roles, max_bonus_points
)
SELECT service_id, ARRAY['stage_leader'::public.servant_role], 17
FROM manual_bonus_test_ids
ON CONFLICT (service_id) DO UPDATE SET
  bonus_roles = EXCLUDED.bonus_roles,
  max_bonus_points = EXCLUDED.max_bonus_points;

-- Authenticate as Super Admin and verify feature-registry dependency rules.
SET LOCAL ROLE authenticated;
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT super_admin FROM manual_bonus_test_ids)
);

SELECT pg_temp.manual_bonus_set_features(
  (SELECT service_id FROM manual_bonus_test_ids),
  true, false, false, false, false
);
SELECT public.set_bonus_points_settings(
  (SELECT service_id FROM manual_bonus_test_ids),
  ARRAY[
    'overall_leader'::public.servant_role,
    'overall_helper'::public.servant_role,
    'class_leader'::public.servant_role
  ],
  100
);

-- bonus_points works independently while both point store and notebook are off.
DO $independent_award$
DECLARE
  v_result jsonb;
BEGIN
  v_result := public.award_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_b FROM manual_bonus_test_ids),
    7,
    'مشاركة مميزة',
    (SELECT award_operation_c FROM manual_bonus_test_ids)
  );
  IF (v_result ->> 'new_total')::bigint <> 7 THEN
    RAISE EXCEPTION 'Super Admin award did not return the expected total';
  END IF;
END;
$independent_award$;

-- points_store may be enabled with bonus_points when notebook is disabled.
SELECT pg_temp.manual_bonus_set_features(
  (SELECT service_id FROM manual_bonus_test_ids),
  true, true, false, false, false
);

DO $dependency_rules$
DECLARE
  v_service_id uuid := (SELECT service_id FROM manual_bonus_test_ids);
BEGIN
  BEGIN
    PERFORM pg_temp.manual_bonus_set_features(v_service_id, false, true, false, false, false);
    RAISE EXCEPTION 'points_store_without_notebook_or_bonus_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    PERFORM pg_temp.manual_bonus_set_features(v_service_id, true, false, false, true, false);
    RAISE EXCEPTION 'pos_without_points_store_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    PERFORM pg_temp.manual_bonus_set_features(v_service_id, true, false, false, false, true);
    RAISE EXCEPTION 'season_reset_without_points_store_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  -- The OR clause is retained: either notebook OR manual bonus is sufficient.
  PERFORM pg_temp.manual_bonus_set_features(v_service_id, true, true, false, false, false);
  -- Return to bonus-only mode so normal servant awards below also prove
  -- independence from both points_store and Spiritual Notebook.
  PERFORM pg_temp.manual_bonus_set_features(v_service_id, true, false, false, false, false);
END;
$dependency_rules$;

-- An overall leader configures allowed roles and the maximum. The notebook's
-- independent bonus configuration must remain unchanged.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT overall_leader FROM manual_bonus_test_ids)
);
SELECT public.set_bonus_points_settings(
  (SELECT service_id FROM manual_bonus_test_ids),
  ARRAY[
    'overall_leader'::public.servant_role,
    'overall_helper'::public.servant_role,
    'class_leader'::public.servant_role
  ],
  100
);

DO $settings_independence$
DECLARE
  v_notebook_roles public.servant_role[];
  v_notebook_max integer;
  v_manual_roles public.servant_role[];
  v_manual_max integer;
BEGIN
  SELECT bonus_roles, max_bonus_points
  INTO v_notebook_roles, v_notebook_max
  FROM public.spiritual_notebook_settings
  WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids);

  SELECT bonus_roles, max_bonus_points
  INTO v_manual_roles, v_manual_max
  FROM public.bonus_points_settings
  WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids);

  IF v_notebook_roles IS DISTINCT FROM ARRAY['stage_leader'::public.servant_role]
     OR v_notebook_max <> 17 THEN
    RAISE EXCEPTION 'manual settings update changed Spiritual Notebook bonus settings';
  END IF;
  IF v_manual_max <> 100
     OR NOT ('class_leader'::public.servant_role = ANY(v_manual_roles)) THEN
    RAISE EXCEPTION 'manual bonus settings did not save the requested configuration';
  END IF;
END;
$settings_independence$;

-- Class servant cannot manage settings even though they can be assigned a role.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT class_servant FROM manual_bonus_test_ids)
);
DO $class_servant_settings_denied$
BEGIN
  BEGIN
    PERFORM public.set_bonus_points_settings(
      (SELECT service_id FROM manual_bonus_test_ids),
      ARRAY['class_servant'::public.servant_role],
      50
    );
    RAISE EXCEPTION 'class_servant_changed_bonus_settings';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$class_servant_settings_denied$;

-- Overall leader and class leader can award; class leader cannot cross classes.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT overall_leader FROM manual_bonus_test_ids)
);
DO $overall_leader_award$
DECLARE
  v_result jsonb;
BEGIN
  v_result := public.award_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids),
    10, 'تفوق في الخدمة',
    (SELECT award_operation_a FROM manual_bonus_test_ids)
  );
  IF (v_result ->> 'new_total')::bigint <> 10 THEN
    RAISE EXCEPTION 'overall leader award total mismatch';
  END IF;
END;
$overall_leader_award$;

SELECT pg_temp.manual_bonus_as_actor(
  (SELECT class_leader FROM manual_bonus_test_ids)
);
DO $class_leader_award$
DECLARE
  v_result jsonb;
BEGIN
  v_result := public.award_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids),
    5, 'مساعدة زميل',
    (SELECT award_operation_b FROM manual_bonus_test_ids)
  );
  IF (v_result ->> 'new_total')::bigint <> 15 THEN
    RAISE EXCEPTION 'class leader award total mismatch';
  END IF;

  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_b FROM manual_bonus_test_ids),
      5, 'خارج الفصل',
      gen_random_uuid()
    );
    RAISE EXCEPTION 'class_leader_awarded_outside_assigned_class';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'student_out_of_scope' THEN RAISE; END IF;
  END;
END;
$class_leader_award$;

-- A role outside bonus_roles is rejected even when it is an active servant.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT stage_leader FROM manual_bonus_test_ids)
);
DO $role_not_allowed$
BEGIN
  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_a FROM manual_bonus_test_ids),
      1, 'دور غير مسموح',
      gen_random_uuid()
    );
    RAISE EXCEPTION 'role_not_in_bonus_roles_was_accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'manual_bonus_not_allowed' THEN RAISE; END IF;
  END;
END;
$role_not_allowed$;

-- The operation id retry returns the same row; changed parameters conflict.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT overall_leader FROM manual_bonus_test_ids)
);
DO $idempotency$
DECLARE
  v_first jsonb;
  v_retry jsonb;
BEGIN
  v_first := public.award_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids),
    10, 'تفوق في الخدمة',
    (SELECT award_operation_a FROM manual_bonus_test_ids)
  );
  v_retry := public.award_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids),
    10, 'تفوق في الخدمة',
    (SELECT award_operation_a FROM manual_bonus_test_ids)
  );
  IF v_first ->> 'transaction_id' IS DISTINCT FROM v_retry ->> 'transaction_id' THEN
    RAISE EXCEPTION 'identical retry returned a different ledger row';
  END IF;

  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_a FROM manual_bonus_test_ids),
      11, 'تفوق في الخدمة',
      (SELECT award_operation_a FROM manual_bonus_test_ids)
    );
    RAISE EXCEPTION 'operation_id_reuse_with_different_parameters_was_accepted';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END;
$idempotency$;

-- Amount maximum and trimmed required reason are enforced.
DO $award_validation$
BEGIN
  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_a FROM manual_bonus_test_ids),
      101, 'تجاوز الحد',
      gen_random_uuid()
    );
    RAISE EXCEPTION 'bonus_maximum_was_not_enforced';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;

  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_a FROM manual_bonus_test_ids),
      1, '   ',
      gen_random_uuid()
    );
    RAISE EXCEPTION 'empty_bonus_reason_was_accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
END;
$award_validation$;

-- Disabled module fails closed, regardless of caller role.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT super_admin FROM manual_bonus_test_ids)
);
SELECT pg_temp.manual_bonus_set_features(
  (SELECT service_id FROM manual_bonus_test_ids),
  false, false, false, false, false
);
DO $module_disabled$
BEGIN
  BEGIN
    PERFORM public.award_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT student_a FROM manual_bonus_test_ids),
      1, 'الموديول متوقف',
      gen_random_uuid()
    );
    RAISE EXCEPTION 'award_worked_with_bonus_module_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:bonus_points' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.get_bonus_points_settings(
      (SELECT service_id FROM manual_bonus_test_ids)
    );
    RAISE EXCEPTION 'settings_read_worked_with_bonus_module_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:bonus_points' THEN RAISE; END IF;
  END;
END;
$module_disabled$;

-- Re-enable both modules needed for store balance/analytics. Notebook remains off.
SELECT pg_temp.manual_bonus_set_features(
  (SELECT service_id FROM manual_bonus_test_ids),
  true, true, false, false, false
);

-- Store balance and analytics must include the manual ledger rows.
DO $store_analytics$
DECLARE
  v_balance bigint;
  v_analytics jsonb;
  v_earned numeric;
BEGIN
  v_balance := public.get_student_points_balance(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids)
  );
  IF v_balance <> 15 THEN
    RAISE EXCEPTION 'points-store balance did not include manual bonus rows; got %', v_balance;
  END IF;

  v_analytics := public.get_points_analytics(
    (SELECT service_id FROM manual_bonus_test_ids),
    'earned', NULL, false
  );
  v_earned := (v_analytics #>> '{summary,total}')::numeric;
  IF v_earned <> 22 THEN
    RAISE EXCEPTION 'points analytics did not include manual bonuses; expected 22, got %', v_earned;
  END IF;
END;
$store_analytics$;

-- Insert a later spend to make the reversal produce a negative balance. The
-- reversal must still append the exact negative amount without a floor at zero.
RESET ROLE;
INSERT INTO public.points_transactions(
  service_id, service_student_id, season_id, transaction_type, points,
  operation_id, description, metadata
)
SELECT
  ids.service_id, ids.membership_a, ps.id, 'spend', 25,
  gen_random_uuid(), 'Manual bonus reversal negative-balance test',
  '{}'::jsonb
FROM manual_bonus_test_ids ids
JOIN public.points_seasons ps
  ON ps.service_id = ids.service_id AND ps.ended_at IS NULL;

SET LOCAL ROLE authenticated;
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT class_leader FROM manual_bonus_test_ids)
);
DO $reversal_permissions$
BEGIN
  BEGIN
    PERFORM public.reverse_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT id FROM public.points_transactions
       WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids)
         AND source_type = 'manual_bonus'
         AND metadata ->> 'reason' = 'تفوق في الخدمة'
       LIMIT 1),
      gen_random_uuid(),
      'محاولة غير مسموحة'
    );
    RAISE EXCEPTION 'class_leader_reversed_manual_bonus';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$reversal_permissions$;

SELECT pg_temp.manual_bonus_as_actor(
  (SELECT overall_leader FROM manual_bonus_test_ids)
);
DO $reversal$
DECLARE
  v_original_id uuid;
  v_first jsonb;
  v_retry jsonb;
  v_new_total bigint;
BEGIN
  SELECT id INTO v_original_id
  FROM public.points_transactions
  WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids)
    AND source_type = 'manual_bonus'
    AND metadata ->> 'reason' = 'تفوق في الخدمة'
  ORDER BY created_at
  LIMIT 1;

  v_first := public.reverse_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    v_original_id,
    (SELECT reversal_operation_a FROM manual_bonus_test_ids),
    'تم تسجيل المكافأة بالخطأ'
  );
  v_retry := public.reverse_manual_bonus(
    (SELECT service_id FROM manual_bonus_test_ids),
    v_original_id,
    (SELECT reversal_operation_a FROM manual_bonus_test_ids),
    'تم تسجيل المكافأة بالخطأ'
  );
  IF v_first ->> 'transaction_id' IS DISTINCT FROM v_retry ->> 'transaction_id' THEN
    RAISE EXCEPTION 'reversal idempotent retry returned a different row';
  END IF;

  v_new_total := (v_first ->> 'new_total')::bigint;
  IF v_new_total <> -20 THEN
    RAISE EXCEPTION 'reversal should allow negative balance -20, got %', v_new_total;
  END IF;

  BEGIN
    PERFORM public.reverse_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      v_original_id,
      gen_random_uuid(),
      'محاولة عكس ثانية'
    );
    RAISE EXCEPTION 'manual bonus was reversed more than once';
  EXCEPTION WHEN unique_violation THEN
    IF SQLERRM <> 'bonus_already_reversed' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.reverse_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT id FROM public.points_transactions
       WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids)
         AND operation_id = (SELECT award_operation_c FROM manual_bonus_test_ids)),
      (SELECT award_operation_c FROM manual_bonus_test_ids),
      'تعارض رقم العملية'
    );
    RAISE EXCEPTION 'reversal operation id conflict was accepted';
  EXCEPTION WHEN unique_violation THEN
    IF SQLERRM <> 'operation_id_conflict' THEN RAISE; END IF;
  END;
END;
$reversal$;

-- History exposes the original row and marks it reversed.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT class_leader FROM manual_bonus_test_ids)
);
DO $history$
DECLARE
  v_history jsonb;
BEGIN
  v_history := public.get_manual_bonus_history(
    (SELECT service_id FROM manual_bonus_test_ids),
    (SELECT student_a FROM manual_bonus_test_ids),
    50, 0
  );
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_history -> 'transactions') item
    WHERE item ->> 'reason' = 'تفوق في الخدمة'
      AND (item ->> 'is_reversed')::boolean
  ) THEN
    RAISE EXCEPTION 'manual bonus history did not mark the reversed row';
  END IF;
  IF (v_history ->> 'current_total')::bigint <> -20 THEN
    RAISE EXCEPTION 'manual bonus history current total is incorrect';
  END IF;
END;
$history$;

-- Closed-season bonuses cannot be reversed after a new season is opened.
RESET ROLE;
INSERT INTO public.points_transactions(
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description, metadata, performed_by
)
SELECT
  ids.service_id, ids.membership_b, ps.id, 'earn', 3,
  'manual_bonus', gen_random_uuid(), ids.closed_award_operation,
  'مكافأة قبل إغلاق الموسم',
  pg_catalog.jsonb_build_object(
    'reason', 'قبل إغلاق الموسم',
    'service_student_id', ids.membership_b,
    'student_id', ids.student_b,
    'student_name', 'Manual Bonus Student B',
    'balance_after', 10
  ),
  ids.overall_leader
FROM manual_bonus_test_ids ids
JOIN public.points_seasons ps
  ON ps.service_id = ids.service_id AND ps.ended_at IS NULL;

UPDATE public.points_seasons
SET ended_at = pg_catalog.clock_timestamp(),
    ended_by = (SELECT overall_leader FROM manual_bonus_test_ids)
WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids)
  AND ended_at IS NULL;

INSERT INTO public.points_seasons(service_id, started_at, started_by)
SELECT service_id, pg_catalog.clock_timestamp(), overall_leader
FROM manual_bonus_test_ids;

SET LOCAL ROLE authenticated;
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT overall_leader FROM manual_bonus_test_ids)
);
DO $closed_season_reversal$
BEGIN
  BEGIN
    PERFORM public.reverse_manual_bonus(
      (SELECT service_id FROM manual_bonus_test_ids),
      (SELECT id FROM public.points_transactions
       WHERE service_id = (SELECT service_id FROM manual_bonus_test_ids)
         AND source_type = 'manual_bonus'
         AND metadata ->> 'reason' = 'قبل إغلاق الموسم'),
      gen_random_uuid(),
      'محاولة بعد إغلاق الموسم'
    );
    RAISE EXCEPTION 'closed-season manual bonus was reversed';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'manual_bonus_season_is_closed' THEN RAISE; END IF;
  END;
END;
$closed_season_reversal$;

-- A new service inserted by an authenticated Super Admin gets all 11 flags
-- and the independent settings row from its AFTER INSERT trigger.
SELECT pg_temp.manual_bonus_as_actor(
  (SELECT super_admin FROM manual_bonus_test_ids)
);
INSERT INTO public.services(id, name, church_name, meeting_start_time)
SELECT new_service_id, 'Manual Bonus Trigger Test Service',
       'Test Church', '15:00'::time
FROM manual_bonus_test_ids;

DO $new_service_all_modules$
DECLARE
  v_service_id uuid := (SELECT new_service_id FROM manual_bonus_test_ids);
  v_flag_count integer;
  v_enabled_count integer;
  v_settings_count integer;
  v_roles public.servant_role[];
  v_max integer;
BEGIN
  SELECT count(*), count(*) FILTER (WHERE enabled)
  INTO v_flag_count, v_enabled_count
  FROM public.service_features WHERE service_id = v_service_id;
  SELECT count(*), max_bonus_points
  INTO v_settings_count, v_max
  FROM public.bonus_points_settings
  WHERE service_id = v_service_id
  GROUP BY max_bonus_points;
  SELECT bonus_roles INTO v_roles
  FROM public.bonus_points_settings WHERE service_id = v_service_id;

  IF v_flag_count <> 11 OR v_enabled_count <> 11 THEN
    RAISE EXCEPTION 'new service expected 11 enabled feature rows, got % / %',
      v_flag_count, v_enabled_count;
  END IF;
  IF v_settings_count <> 1
     OR v_roles IS DISTINCT FROM ARRAY['class_leader'::public.servant_role]
     OR v_max <> 0 THEN
    RAISE EXCEPTION 'new service bonus settings row/default is missing or incorrect';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger bonus_trigger
    JOIN pg_catalog.pg_trigger feature_trigger
      ON feature_trigger.tgrelid = bonus_trigger.tgrelid
    JOIN pg_catalog.pg_trigger season_trigger
      ON season_trigger.tgrelid = bonus_trigger.tgrelid
    WHERE bonus_trigger.tgrelid = 'public.services'::regclass
      AND bonus_trigger.tgname = 'services_zzz_seed_bonus_points_settings'
      AND feature_trigger.tgname = 'services_000_seed_service_features'
      AND season_trigger.tgname = 'services_create_initial_points_season'
      AND bonus_trigger.tgname > feature_trigger.tgname
      AND bonus_trigger.tgname > season_trigger.tgname
      AND (bonus_trigger.tgtype & 4) = 4
      AND (bonus_trigger.tgtype & 2) = 0
  ) THEN
    RAISE EXCEPTION 'bonus settings seed trigger must run after existing service seed triggers';
  END IF;
END;
$new_service_all_modules$;

-- Authenticated users cannot directly write the settings table.
DO $settings_write_privileges$
DECLARE
  v_restrictive_gate_count integer;
  v_read_policy_count integer;
BEGIN
  IF has_table_privilege('authenticated', 'public.bonus_points_settings', 'INSERT')
     OR has_table_privilege('authenticated', 'public.bonus_points_settings', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.bonus_points_settings', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated has direct bonus_points_settings write privileges';
  END IF;

  IF NOT (
    SELECT c.relrowsecurity
    FROM pg_catalog.pg_class c
    WHERE c.oid = 'public.bonus_points_settings'::regclass
  ) THEN
    RAISE EXCEPTION 'bonus_points_settings row-level security is not enabled';
  END IF;

  SELECT count(*) INTO v_restrictive_gate_count
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'bonus_points_settings'
    AND policyname = 'bonus_points_settings_feature_gate'
    AND permissive = 'RESTRICTIVE';
  SELECT count(*) INTO v_read_policy_count
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'bonus_points_settings'
    AND policyname = 'bonus_points_settings_read'
    AND cmd = 'SELECT';
  IF v_restrictive_gate_count <> 1 OR v_read_policy_count <> 1 THEN
    RAISE EXCEPTION 'bonus_points_settings read/feature-gate RLS policies are missing';
  END IF;
END;
$settings_write_privileges$;

RESET ROLE;
ROLLBACK;
