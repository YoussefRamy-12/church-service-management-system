-- Service module feature-flag regression tests.
-- Run only on a disposable local Supabase database after applying
-- 20261216090100_service_module_feature_flags.sql. Every fixture is rolled back.

BEGIN;

CREATE TEMP TABLE service_feature_test_ids AS
SELECT
  gen_random_uuid() AS service_id,
  gen_random_uuid() AS authenticated_service_id,
  gen_random_uuid() AS super_admin,
  gen_random_uuid() AS leader,
  gen_random_uuid() AS student_id,
  gen_random_uuid() AS membership_id,
  gen_random_uuid() AS stage_id,
  gen_random_uuid() AS class_id,
  gen_random_uuid() AS weekly_lesson_id,
  gen_random_uuid() AS notebook_operation_id;

INSERT INTO public.services(id, name, church_name, meeting_start_time)
SELECT service_id, 'Feature Flag Test Service', 'Test Church', '15:00'::time
FROM service_feature_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated',
       id::text || '@service-features.invalid', '', pg_catalog.now(),
       '{}'::jsonb, '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
FROM (
  SELECT super_admin AS id FROM service_feature_test_ids
  UNION ALL SELECT leader FROM service_feature_test_ids
) actors;

INSERT INTO public.system_administrators(auth_user_id, status)
SELECT super_admin, 'active' FROM service_feature_test_ids;

-- A service created by an authenticated Super Admin must receive its module
-- registry before the initial-points-season AFTER INSERT trigger runs.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

INSERT INTO public.services(id, name, church_name, meeting_start_time)
SELECT authenticated_service_id, 'Authenticated Trigger Test Service',
       'Test Church', '15:00'::time
FROM service_feature_test_ids;

DO $authenticated_service_triggers$
DECLARE
  v_service_id uuid := (SELECT authenticated_service_id FROM service_feature_test_ids);
  v_feature_count integer;
  v_enabled_count integer;
  v_open_season_count integer;
BEGIN
  SELECT count(*), count(*) FILTER (WHERE enabled)
  INTO v_feature_count, v_enabled_count
  FROM public.service_features
  WHERE service_id = v_service_id;

  SELECT count(*) INTO v_open_season_count
  FROM public.points_seasons
  WHERE service_id = v_service_id
    AND ended_at IS NULL;

  IF v_feature_count <> 10 OR v_enabled_count <> 10 THEN
    RAISE EXCEPTION
      'authenticated service insert expected 10 enabled feature rows, got % rows / % enabled',
      v_feature_count, v_enabled_count;
  END IF;

  IF v_open_season_count <> 1 THEN
    RAISE EXCEPTION
      'authenticated service insert expected one open points season, got %',
      v_open_season_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger seed_trigger
    JOIN pg_catalog.pg_trigger season_trigger
      ON seed_trigger.tgrelid = season_trigger.tgrelid
    WHERE seed_trigger.tgrelid = 'public.services'::regclass
      AND seed_trigger.tgname = 'services_000_seed_service_features'
      AND season_trigger.tgname = 'services_create_initial_points_season'
      AND seed_trigger.tgname < season_trigger.tgname
      AND (seed_trigger.tgtype & 4) = 4
      AND (season_trigger.tgtype & 4) = 4
      AND (seed_trigger.tgtype & 2) = 0
      AND (season_trigger.tgtype & 2) = 0
  ) THEN
    RAISE EXCEPTION 'service feature seed trigger must sort before the initial season AFTER INSERT trigger';
  END IF;
END;
$authenticated_service_triggers$;

RESET ROLE;

INSERT INTO public.stages(id, service_id, name)
SELECT stage_id, service_id, 'Feature Test Stage' FROM service_feature_test_ids;

INSERT INTO public.classes(id, stage_id, service_id, name)
SELECT class_id, stage_id, service_id, 'Feature Test Class'
FROM service_feature_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT leader, service_id, 'Feature Test Leader', '01000009991',
       DATE '1980-01-01', 'عمل',
       'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM service_feature_test_ids;

INSERT INTO public.students(id, service_id, name, current_class_id, approval_status)
SELECT student_id, service_id, 'Feature Test Student', class_id,
       'approved'::public.student_approval_status
FROM service_feature_test_ids;

INSERT INTO public.service_students(id, student_id, service_id, class_id, status)
SELECT membership_id, student_id, service_id, class_id, 'active'
FROM service_feature_test_ids;

INSERT INTO public.weekly_lessons(
  id, service_id, stage_id, week_start, storage_path, file_name, uploaded_by
)
SELECT weekly_lesson_id, service_id, stage_id,
       date_trunc('week', pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date,
       service_id::text || '/' || stage_id::text || '/lesson.pdf',
       'lesson.pdf', leader
FROM service_feature_test_ids;

-- Existing services must have all registered flags after the migration backfill.
DO $backfill_and_seed$
DECLARE
  v_service_id uuid := (SELECT service_id FROM service_feature_test_ids);
  v_count integer;
BEGIN
  IF EXISTS (
    SELECT s.id
    FROM public.services s
    LEFT JOIN public.service_features sf ON sf.service_id = s.id
    GROUP BY s.id
    HAVING count(sf.feature_key) <> 10 OR NOT bool_and(sf.enabled)
  ) THEN
    RAISE EXCEPTION 'service_features backfill did not seed exactly 10 registered keys for every service';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.service_features
  WHERE service_id = v_service_id
    AND enabled;

  IF v_count <> 10 THEN
    RAISE EXCEPTION 'new service trigger expected 10 enabled flags, got %', v_count;
  END IF;
END;
$backfill_and_seed$;

DO $storage_gate$
DECLARE
  v_policy_count integer;
BEGIN
  SELECT count(*) INTO v_policy_count
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage'
    AND tablename = 'objects'
    AND policyname = 'weekly_lessons_storage_feature_gate'
    AND permissive = 'RESTRICTIVE';
  IF v_policy_count <> 1 THEN
    RAISE EXCEPTION 'weekly_lessons_storage_feature_gate policy is missing';
  END IF;
END;
$storage_gate$;

-- Super Admin can read and atomically set the complete feature registry.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true,
    'follow_up', true,
    'reports', true,
    'weekly_prep', true,
    'spiritual_notebook', true,
    'export', true,
    'graduation', true,
    'points_store', true,
    'pos', true,
    'season_reset', true
  )
);

DO $admin_read$
DECLARE
  v_rpc_count integer;
  v_table_count integer;
BEGIN
  SELECT count(*) INTO v_rpc_count
  FROM public.get_service_features(
    (SELECT service_id FROM service_feature_test_ids)
  );
  SELECT count(*) INTO v_table_count
  FROM public.service_features
  WHERE service_id = (SELECT service_id FROM service_feature_test_ids);
  IF v_rpc_count <> 10 OR v_table_count <> 10 THEN
    RAISE EXCEPTION
      'Super Admin read expected 10 rows via RPC and RLS table query, got RPC %, table %',
      v_rpc_count, v_table_count;
  END IF;
END;
$admin_read$;

-- The server rejects every dependency violation, even if the client submits it.
DO $dependency_checks$
DECLARE
  v_service_id uuid := (SELECT service_id FROM service_feature_test_ids);
BEGIN
  BEGIN
    PERFORM public.set_service_features(v_service_id, pg_catalog.jsonb_build_object(
      'attendance', false, 'follow_up', true, 'reports', true, 'weekly_prep', true,
      'spiritual_notebook', true, 'export', true, 'graduation', true,
      'points_store', true, 'pos', true, 'season_reset', true
    ));
    RAISE EXCEPTION 'reports_without_attendance_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    PERFORM public.set_service_features(v_service_id, pg_catalog.jsonb_build_object(
      'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
      'spiritual_notebook', true, 'export', true, 'graduation', true,
      'points_store', false, 'pos', true, 'season_reset', false
    ));
    RAISE EXCEPTION 'pos_without_points_store_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    PERFORM public.set_service_features(v_service_id, pg_catalog.jsonb_build_object(
      'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
      'spiritual_notebook', false, 'export', true, 'graduation', true,
      'points_store', true, 'pos', false, 'season_reset', false
    ));
    RAISE EXCEPTION 'points_store_without_point_source_was_accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END;
$dependency_checks$;

-- Leaders can read flags for their service but cannot manage them.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

DO $leader_denied$
BEGIN
  BEGIN
    PERFORM public.set_service_features(
      (SELECT service_id FROM service_feature_test_ids),
      pg_catalog.jsonb_build_object(
        'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
        'spiritual_notebook', true, 'export', true, 'graduation', true,
        'points_store', true, 'pos', true, 'season_reset', true
      )
    );
    RAISE EXCEPTION 'service_leader_changed_service_features';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$leader_denied$;

DO $write_privileges$
BEGIN
  IF has_table_privilege('authenticated', 'public.service_features', 'INSERT')
     OR has_table_privilege('authenticated', 'public.service_features', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.service_features', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated has direct service_features write privileges';
  END IF;
END;
$write_privileges$;

DO $leader_read$
DECLARE
  v_rpc_count integer;
  v_table_count integer;
BEGIN
  SELECT count(*) INTO v_rpc_count
  FROM public.get_service_features((SELECT service_id FROM service_feature_test_ids));
  SELECT count(*) INTO v_table_count
  FROM public.service_features
  WHERE service_id = (SELECT service_id FROM service_feature_test_ids);
  IF v_rpc_count <> 10 OR v_table_count <> 10 THEN
    RAISE EXCEPTION
      'service leader feature read expected 10 rows via RPC and RLS table query, got RPC %, table %',
      v_rpc_count, v_table_count;
  END IF;
END;
$leader_read$;

-- POS is denied independently of points_store; the RPC guard applies to
-- Super Admin and leaders alike.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', true, 'pos', false, 'season_reset', false
  )
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

DO $pos_disabled$
BEGIN
  BEGIN
    PERFORM public.pos_lookup_student(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT student_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_pos_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:pos' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.pos_spend_points(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT student_id FROM service_feature_test_ids),
      1, gen_random_uuid(), NULL
    );
    RAISE EXCEPTION 'disabled_pos_spend_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:pos' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_id FROM service_feature_test_ids),
      gen_random_uuid(), gen_random_uuid()
    );
    RAISE EXCEPTION 'disabled_pos_undo_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:pos' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.get_my_pos_transactions(
      (SELECT service_id FROM service_feature_test_ids), 20
    );
    RAISE EXCEPTION 'disabled_pos_history_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:pos' THEN RAISE; END IF;
  END;
END;
$pos_disabled$;

-- A disabled module's restrictive table policy applies to Super Admin too.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', false, 'pos', false, 'season_reset', false
  )
);

DO $super_admin_restricted$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.points_seasons
  WHERE service_id = (SELECT service_id FROM service_feature_test_ids);
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Super Admin bypassed the disabled POS-independent points feature gate';
  END IF;
END;
$super_admin_restricted$;

-- Disable the whole points module. RPC and table access must both fail closed.
SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', false, 'pos', false, 'season_reset', false
  )
);

DO $points_disabled$
BEGIN
  BEGIN
    PERFORM public.get_points_seasons(
      (SELECT service_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_points_store_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.get_student_points_balance(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT student_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_points_balance_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.get_points_transaction_history(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT student_id FROM service_feature_test_ids), 20, 0
    );
    RAISE EXCEPTION 'disabled_points_history_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.grant_points_store_operator(
      (SELECT service_id FROM service_feature_test_ids), gen_random_uuid()
    );
    RAISE EXCEPTION 'disabled_operator_grant_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.revoke_points_store_operator(
      (SELECT service_id FROM service_feature_test_ids), gen_random_uuid()
    );
    RAISE EXCEPTION 'disabled_operator_revoke_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.get_points_analytics(
      (SELECT service_id FROM service_feature_test_ids), 'points', NULL, false
    );
    RAISE EXCEPTION 'disabled_points_analytics_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.get_points_cards_data(
      (SELECT service_id FROM service_feature_test_ids), NULL, NULL
    );
    RAISE EXCEPTION 'disabled_points_cards_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.pos_lookup_student(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT student_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'POS_accepted_when_points_store_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;
END;
$points_disabled$;

-- The service-role reset endpoint must also respect points_store being off.
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"role":"service_role"}',
  true
);
DO $points_store_reset_disabled$
BEGIN
  BEGIN
    PERFORM * FROM public.reset_points_season_for_actor(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT leader FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'reset_accepted_when_points_store_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.reset_points_season(
      (SELECT service_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'legacy_reset_accepted_when_points_store_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:points_store' THEN RAISE; END IF;
  END;
END;
$points_store_reset_disabled$;

-- The report-specific directory RPC is gated even though its source
-- membership tables remain shared and readable by other core workflows.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', false, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', false, 'pos', false, 'season_reset', false
  )
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
DO $reports_disabled$
BEGIN
  BEGIN
    PERFORM * FROM public.get_service_student_report_directory(
      (SELECT service_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_reports_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:reports' THEN RAISE; END IF;
  END;
END;
$reports_disabled$;

-- Weekly preparation RPCs are blocked when their module is disabled.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', false,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', false, 'pos', false, 'season_reset', false
  )
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
DO $weekly_disabled$
BEGIN
  BEGIN
    PERFORM public.review_weekly_preparation(
      (SELECT weekly_lesson_id FROM service_feature_test_ids),
      gen_random_uuid(),
      'approved',
      NULL
    );
    RAISE EXCEPTION 'disabled_weekly_prep_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:weekly_prep' THEN RAISE; END IF;
  END;
END;
$weekly_disabled$;

-- Spiritual Notebook submission is blocked before it can write any records.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', false, 'export', true, 'graduation', true,
    'points_store', false, 'pos', false, 'season_reset', false
  )
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
DO $notebook_disabled$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.get_service_student_directory(
      (SELECT service_id FROM service_feature_test_ids)
    )
  ) THEN
    RAISE EXCEPTION 'shared_service_student_directory_should_remain_available';
  END IF;

  BEGIN
    PERFORM public.submit_spiritual_notebook(
      (SELECT membership_id FROM service_feature_test_ids),
      DATE '2026-12-18',
      ARRAY[]::uuid[],
      0,
      NULL,
      (SELECT notebook_operation_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_spiritual_notebook_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:spiritual_notebook' THEN RAISE; END IF;
  END;
END;
$notebook_disabled$;

-- Season reset is separately gated, and its SECURITY DEFINER RPC remains
-- service_role-only. A disabled reset must be rejected before changing seasons.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);
SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', true, 'pos', true, 'season_reset', false
  )
);

RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_catalog.set_config('request.jwt.claims', '{"role":"service_role"}', true);

DO $reset_disabled$
BEGIN
  BEGIN
    PERFORM * FROM public.reset_points_season_for_actor(
      (SELECT service_id FROM service_feature_test_ids),
      (SELECT leader FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'disabled_season_reset_rpc_was_accepted';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:season_reset' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM * FROM public.reset_points_season(
      (SELECT service_id FROM service_feature_test_ids)
    );
    RAISE EXCEPTION 'legacy_reset_accepted_when_season_reset_disabled';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    IF SQLERRM <> 'module_disabled:season_reset' THEN RAISE; END IF;
  END;
END;
$reset_disabled$;

-- Re-enable all features and verify access is restored.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT super_admin::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT super_admin::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

SELECT public.set_service_features(
  (SELECT service_id FROM service_feature_test_ids),
  pg_catalog.jsonb_build_object(
    'attendance', true, 'follow_up', true, 'reports', true, 'weekly_prep', true,
    'spiritual_notebook', true, 'export', true, 'graduation', true,
    'points_store', true, 'pos', true, 'season_reset', true
  )
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  (SELECT leader::text FROM service_feature_test_ids),
  true
);
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  pg_catalog.jsonb_build_object(
    'sub', (SELECT leader::text FROM service_feature_test_ids),
    'role', 'authenticated'
  )::text,
  true
);

DO $reenabled$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_points_seasons(
    (SELECT service_id FROM service_feature_test_ids)
  );
  IF v_count < 1 THEN
    RAISE EXCEPTION 're-enabled points_store did not restore RPC access';
  END IF;
END;
$reenabled$;

DO $module_policy_inventory$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'follow_up_records'
    AND policyname = 'follow_up_records_feature_gate'
    AND permissive = 'RESTRICTIVE';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'follow_up_records_feature_gate policy is missing';
  END IF;
END;
$module_policy_inventory$;

ROLLBACK;
