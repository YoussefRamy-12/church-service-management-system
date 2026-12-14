-- Points Store Phase 1 regression tests.
-- Run only on a disposable local Supabase database after applying
-- 20261215090000_points_store_core.sql. This script rolls back every fixture.
BEGIN;

CREATE TEMP TABLE points_test_ids AS
SELECT
  gen_random_uuid() AS service_a,
  gen_random_uuid() AS service_b,
  gen_random_uuid() AS student_id,
  gen_random_uuid() AS leader_a,
  gen_random_uuid() AS leader_b,
  gen_random_uuid() AS stage_a,
  gen_random_uuid() AS stage_b,
  gen_random_uuid() AS class_a,
  gen_random_uuid() AS class_b,
  gen_random_uuid() AS membership_a,
  gen_random_uuid() AS membership_b,
  gen_random_uuid() AS submission_a,
  gen_random_uuid() AS submission_b,
  gen_random_uuid() AS submission_zero_backfill,
  gen_random_uuid() AS submission_zero_live,
  gen_random_uuid() AS submission_zero_delete,
  gen_random_uuid() AS operation_id;

INSERT INTO public.services (id, name, church_name, meeting_start_time)
SELECT service_a, 'Points Test A', 'Test Church', '15:00'::time FROM points_test_ids
UNION ALL
SELECT service_b, 'Points Test B', 'Test Church', '16:00'::time FROM points_test_ids;

-- Exercise the real submit RPC's allow_zero_submissions path.
INSERT INTO public.spiritual_notebook_settings (service_id, allow_zero_submissions)
SELECT service_a, true FROM points_test_ids
UNION ALL
SELECT service_b, true FROM points_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated',
       id::text || '@points.invalid', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()
FROM (
  SELECT leader_a AS id FROM points_test_ids
  UNION ALL SELECT leader_b FROM points_test_ids
) actors;

INSERT INTO public.stages (id, service_id, name)
SELECT stage_a, service_a, 'Points Stage A' FROM points_test_ids
UNION ALL
SELECT stage_b, service_b, 'Points Stage B' FROM points_test_ids;

INSERT INTO public.classes (id, stage_id, service_id, name)
SELECT class_a, stage_a, service_a, 'Points Class A' FROM points_test_ids
UNION ALL
SELECT class_b, stage_b, service_b, 'Points Class B' FROM points_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT leader_a, service_a, 'Points Leader A', '01000001001', '1980-01-01',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_test_ids
UNION ALL
SELECT leader_b, service_b, 'Points Leader B', '01000001002', '1980-01-02',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_test_ids;

-- One global identity participates in two independent service memberships.
INSERT INTO public.students (id, service_id, name, current_class_id, approval_status)
SELECT student_id, service_a, 'Shared Points Student', class_a,
       'approved'::public.student_approval_status
FROM points_test_ids;

-- The second membership intentionally reuses the global identity across
-- services and must carry the same verified-link transaction context as the
-- production identity-link workflow.
SELECT set_config('app.verified_link', 'on', true);
SELECT set_config('app.verified_student_id', (SELECT student_id::text FROM points_test_ids), true);
SELECT set_config('app.verified_service_id', (SELECT service_b::text FROM points_test_ids), true);

INSERT INTO public.service_students (
  id, student_id, service_id, class_id, status
)
SELECT membership_a, student_id, service_a, class_a, 'active' FROM points_test_ids
UNION ALL
SELECT membership_b, student_id, service_b, class_b, 'active' FROM points_test_ids;

SELECT set_config('app.verified_link', 'off', true);
SELECT set_config('app.verified_student_id', '', true);
SELECT set_config('app.verified_service_id', '', true);

-- Exercise the historical reconciliation path: create submissions as though
-- they predated the points migration, then reconcile twice.
ALTER TABLE public.spiritual_notebook_submissions
  DISABLE TRIGGER spiritual_notebook_submission_points_credit;

INSERT INTO public.spiritual_notebook_submissions (
  id, service_id, student_id, service_student_id, class_id_at_submission,
  period_start, period_end, period_id, submitted_by,
  activity_points, bonus_points, bonus_reason, total_points
)
SELECT submission_a, service_a, student_id, membership_a, class_a,
       DATE '2026-12-04', DATE '2026-12-10', '2026-12-04_2026-12-10',
       (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_a),
       40, 0, NULL, 40
FROM points_test_ids
UNION ALL
SELECT submission_zero_backfill, service_a, student_id, membership_a, class_a,
       DATE '2026-12-25', DATE '2026-12-31', '2026-12-25_2026-12-31',
       (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_a),
       0, 0, NULL, 0
FROM points_test_ids
UNION ALL
SELECT submission_b, service_b, student_id, membership_b, class_b,
       DATE '2026-12-11', DATE '2026-12-17', '2026-12-11_2026-12-17',
       (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_b),
       90, 0, NULL, 90
FROM points_test_ids;

ALTER TABLE public.spiritual_notebook_submissions
  ENABLE TRIGGER spiritual_notebook_submission_points_credit;

DO $backfill$
DECLARE
  v_first bigint;
  v_second bigint;
  v_count bigint;
BEGIN
  v_first := public.reconcile_spiritual_notebook_points(NULL);
  SELECT count(*) INTO v_count
  FROM public.points_transactions
  WHERE source_type = 'spiritual_notebook_submission'
    AND source_id IN (
      SELECT submission_a FROM points_test_ids
      UNION ALL SELECT submission_b FROM points_test_ids
    );
  v_second := public.reconcile_spiritual_notebook_points(NULL);

  IF v_first <> 2 OR v_second <> 0 OR v_count <> 2 THEN
    RAISE EXCEPTION 'backfill is not idempotent: first %, second %, rows %',
      v_first, v_second, v_count;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.points_transactions
    WHERE source_type = 'spiritual_notebook_submission'
      AND source_id = (SELECT submission_zero_backfill FROM points_test_ids)
  ) THEN
    RAISE EXCEPTION 'zero-point historical submission was credited';
  END IF;
END;
$backfill$;

-- A repeated credit event for the same submission cannot create a second earn.
DO $double_credit$
DECLARE
  v_count bigint;
BEGIN
  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description
  )
  SELECT ss.service_id, ss.id, ps.id, 'earn', 40,
         'spiritual_notebook_submission', p.submission_a,
         gen_random_uuid(), 'Intentional duplicate-credit test'
  FROM points_test_ids p
  JOIN public.service_students ss ON ss.id = p.membership_a
  JOIN public.points_seasons ps ON ps.service_id = ss.service_id AND ps.ended_at IS NULL
  ON CONFLICT (source_type, source_id) DO NOTHING;

  SELECT count(*) INTO v_count
  FROM public.points_transactions pt
  JOIN points_test_ids p
    ON pt.source_id = p.submission_a
  WHERE pt.source_type = 'spiritual_notebook_submission'
    AND pt.transaction_type = 'earn';

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'duplicate notebook credit was not blocked';
  END IF;
END;
$double_credit$;

-- Operation id is unique within a service, even when the source differs.
DO $idempotency$
DECLARE
  v_service uuid;
  v_membership uuid;
  v_season uuid;
  v_operation uuid := gen_random_uuid();
BEGIN
  SELECT service_a, membership_a INTO v_service, v_membership FROM points_test_ids;
  SELECT id INTO v_season FROM public.points_seasons
  WHERE service_id = v_service AND ended_at IS NULL;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id
  ) VALUES (
    v_service, v_membership, v_season, 'reset_marker', 0,
    'test_operation', gen_random_uuid(), v_operation
  );

  BEGIN
    INSERT INTO public.points_transactions (
      service_id, service_student_id, season_id, transaction_type, points,
      source_type, source_id, operation_id
    ) VALUES (
      v_service, v_membership, v_season, 'reset_marker', 0,
      'test_operation', gen_random_uuid(), v_operation
    );
    RAISE EXCEPTION 'duplicate operation_id was accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
END;
$idempotency$;

-- A new submission credits the currently open season atomically via its trigger.
INSERT INTO public.spiritual_notebook_submissions (
  id, service_id, student_id, service_student_id, class_id_at_submission,
  period_start, period_end, period_id, submitted_by,
  activity_points, bonus_points, bonus_reason, total_points
)
SELECT gen_random_uuid(), service_a, student_id, membership_a, class_a,
       DATE '2026-12-18', DATE '2026-12-24', '2026-12-18_2026-12-24',
       (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_a),
       7, 3, 'test bonus', 10
FROM points_test_ids;

-- A real live submission with an empty activity list is accepted when
-- allow_zero_submissions=true; its insert trigger silently skips the earn row.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT leader_a::text FROM points_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT leader_a::text FROM points_test_ids),
                     'role', 'authenticated')::text, true);
SELECT public.submit_spiritual_notebook(
  (SELECT membership_a FROM points_test_ids),
  (now() AT TIME ZONE 'Africa/Cairo')::date
    - ((extract(isodow FROM (now() AT TIME ZONE 'Africa/Cairo'))::integer + 2) % 7),
  ARRAY[]::uuid[],
  0,
  NULL,
  (SELECT submission_zero_live FROM points_test_ids)
);
RESET ROLE;

DO $zero_live_submission$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.points_transactions
    WHERE source_type = 'spiritual_notebook_submission'
      AND source_id = (SELECT submission_zero_live FROM points_test_ids)
  ) THEN
    RAISE EXCEPTION 'zero-point live submission created a ledger row';
  END IF;
END;
$zero_live_submission$;

-- Deleting a zero-point submission is also a no-op for the ledger.
INSERT INTO public.spiritual_notebook_submissions (
  id, service_id, student_id, service_student_id, class_id_at_submission,
  period_start, period_end, period_id, submitted_by,
  activity_points, bonus_points, bonus_reason, total_points
)
SELECT submission_zero_delete, service_a, student_id, membership_a, class_a,
       DATE '2027-01-08', DATE '2027-01-14', '2027-01-08_2027-01-14',
       (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_a),
       0, 0, NULL, 0
FROM points_test_ids;

DELETE FROM public.spiritual_notebook_submissions
WHERE id = (SELECT submission_zero_delete FROM points_test_ids);

DO $zero_delete$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.points_transactions
    WHERE metadata ->> 'submission_id' =
      (SELECT submission_zero_delete::text FROM points_test_ids)
       OR source_id = (SELECT submission_zero_delete FROM points_test_ids)
  ) THEN
    RAISE EXCEPTION 'deleting a zero-point submission created a ledger row';
  END IF;
END;
$zero_delete$;

-- Reconciliation invariant before later edit/delete compensation.
DO $reconciliation_assertion$
DECLARE
  v_mismatch_count bigint;
BEGIN
  SELECT count(*) INTO v_mismatch_count
  FROM (
    SELECT s.id AS service_id,
           COALESCE(n.notebook_total, 0) AS notebook_total,
           COALESCE(l.ledger_earned_total, 0) AS ledger_earned_total
    FROM public.services s
    LEFT JOIN (
      SELECT service_id, SUM(total_points)::bigint AS notebook_total
      FROM public.spiritual_notebook_submissions GROUP BY service_id
    ) n ON n.service_id = s.id
    LEFT JOIN (
      SELECT service_id, SUM(points)::bigint AS ledger_earned_total
      FROM public.points_transactions
      WHERE transaction_type = 'earn'
        AND source_type = 'spiritual_notebook_submission'
      GROUP BY service_id
    ) l ON l.service_id = s.id
    WHERE s.id IN (SELECT service_a FROM points_test_ids
                   UNION ALL SELECT service_b FROM points_test_ids)
  ) totals
  WHERE notebook_total <> ledger_earned_total;

  IF v_mismatch_count <> 0 THEN
    RAISE EXCEPTION 'notebook/ledger earn reconciliation mismatch for % services',
      v_mismatch_count;
  END IF;
END;
$reconciliation_assertion$;

-- A zero-point submission later changed to N creates one +N adjustment.
DO $zero_to_positive$
DECLARE
  v_adjustment_count bigint;
  v_adjustment_total bigint;
  v_earn_count bigint;
BEGIN
  UPDATE public.spiritual_notebook_submissions
  SET total_points = 6
  WHERE id = (SELECT submission_zero_live FROM points_test_ids);

  SELECT count(*) FILTER (WHERE transaction_type = 'adjustment'),
         COALESCE(sum(points) FILTER (WHERE transaction_type = 'adjustment'), 0),
         count(*) FILTER (WHERE transaction_type = 'earn')
  INTO v_adjustment_count, v_adjustment_total, v_earn_count
  FROM public.points_transactions
  WHERE metadata ->> 'submission_id' =
    (SELECT submission_zero_live::text FROM points_test_ids)
     OR source_id = (SELECT submission_zero_live FROM points_test_ids);

  IF v_adjustment_count <> 1 OR v_adjustment_total <> 6 OR v_earn_count <> 0 THEN
    RAISE EXCEPTION 'zero-to-positive adjustment incorrect: rows %, total %, earns %',
      v_adjustment_count, v_adjustment_total, v_earn_count;
  END IF;
END;
$zero_to_positive$;

-- Privileged edits/deletes to a notebook total are compensated by append-only
-- adjustment rows; the original earn row is never rewritten or removed.
DO $notebook_mutation_adjustments$
DECLARE
  v_submission_id uuid := gen_random_uuid();
  v_net bigint;
  v_adjustments bigint;
BEGIN
  INSERT INTO public.spiritual_notebook_submissions (
    id, service_id, student_id, service_student_id, class_id_at_submission,
    period_start, period_end, period_id, submitted_by,
    activity_points, bonus_points, bonus_reason, total_points
  )
  SELECT v_submission_id, service_a, student_id, membership_a, class_a,
         DATE '2026-12-25', DATE '2026-12-31', '2026-12-25_2026-12-31',
         (SELECT id FROM public.servant_profiles WHERE auth_user_id = leader_a),
         3, 0, NULL, 3
  FROM points_test_ids;

  UPDATE public.spiritual_notebook_submissions
  SET total_points = 5
  WHERE id = v_submission_id;

  DELETE FROM public.spiritual_notebook_submissions
  WHERE id = v_submission_id;

  SELECT COALESCE(SUM(
    CASE
      WHEN pt.transaction_type = 'earn' THEN pt.points::bigint
      WHEN pt.transaction_type = 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0),
  count(*) FILTER (WHERE pt.transaction_type = 'adjustment')
  INTO v_net, v_adjustments
  FROM public.points_transactions pt
  WHERE (pt.source_type = 'spiritual_notebook_submission' AND pt.source_id = v_submission_id)
     OR pt.metadata ->> 'submission_id' = v_submission_id::text;

  IF v_net <> 0 OR v_adjustments <> 2 THEN
    RAISE EXCEPTION 'notebook update/delete adjustments incorrect: net %, adjustments %',
      v_net, v_adjustments;
  END IF;
END;
$notebook_mutation_adjustments$;

-- Authenticate as service A's leader: balances must be isolated by membership.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT leader_a::text FROM points_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT leader_a::text FROM points_test_ids),
                     'role', 'authenticated')::text, true);

DO $wallet_isolation$
DECLARE
  v_balance bigint;
BEGIN
  SELECT public.get_student_points_balance(service_a, student_id)
    INTO v_balance FROM points_test_ids;
  IF v_balance <> 56 THEN
    RAISE EXCEPTION 'service A wallet expected 56, got %', v_balance;
  END IF;

  BEGIN
    PERFORM public.get_student_points_balance(
      (SELECT service_b FROM points_test_ids),
      (SELECT student_id FROM points_test_ids)
    );
    RAISE EXCEPTION 'cross-service balance access was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$wallet_isolation$;

RESET ROLE;

-- The second service leader sees only the second service's wallet.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT leader_b::text FROM points_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT leader_b::text FROM points_test_ids),
                     'role', 'authenticated')::text, true);
DO $wallet_b$
DECLARE v_balance bigint;
BEGIN
  SELECT public.get_student_points_balance(service_b, student_id)
    INTO v_balance FROM points_test_ids;
  IF v_balance <> 90 THEN
    RAISE EXCEPTION 'service B wallet expected 90, got %', v_balance;
  END IF;
END;
$wallet_b$;
RESET ROLE;

-- Reset closes the current season, opens exactly one replacement, and
-- leaves the old immutable ledger rows available for history.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
DO $season_reset$
DECLARE
  v_old_season uuid;
  v_new_season uuid;
  v_old_rows bigint;
  v_old_rows_after bigint;
  v_open_count bigint;
BEGIN
  SELECT id INTO v_old_season
  FROM public.points_seasons
  WHERE service_id = (SELECT service_a FROM points_test_ids)
    AND ended_at IS NULL;

  SELECT count(*) INTO v_old_rows
  FROM public.points_transactions
  WHERE season_id = v_old_season;

  v_new_season := public.reset_points_season(
    (SELECT service_a FROM points_test_ids)
  );

  SELECT count(*) INTO v_open_count
  FROM public.points_seasons
  WHERE service_id = (SELECT service_a FROM points_test_ids)
    AND ended_at IS NULL;

  SELECT count(*) INTO v_old_rows_after
  FROM public.points_transactions
  WHERE season_id = v_old_season;

  IF v_open_count <> 1
     OR NOT EXISTS (SELECT 1 FROM public.points_seasons
                    WHERE id = v_old_season AND ended_at IS NOT NULL)
     OR NOT EXISTS (SELECT 1 FROM public.points_seasons
                    WHERE id = v_new_season AND ended_at IS NULL)
     OR v_old_rows_after <> v_old_rows THEN
    RAISE EXCEPTION 'season reset did not preserve history and reset the current balance';
  END IF;
END;
$season_reset$;
RESET ROLE;

-- The authenticated service leader can read the freshly reset wallet.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT leader_a::text FROM points_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT leader_a::text FROM points_test_ids),
                     'role', 'authenticated')::text, true);
DO $post_reset_balance$
DECLARE v_balance bigint;
BEGIN
  SELECT public.get_student_points_balance(service_a, student_id)
    INTO v_balance FROM points_test_ids;
  IF v_balance <> 0 THEN
    RAISE EXCEPTION 'new season balance expected 0, got %', v_balance;
  END IF;
END;
$post_reset_balance$;
RESET ROLE;

-- Authenticated clients have no direct ledger/season write privileges.
SET LOCAL ROLE authenticated;
DO $write_denied$
DECLARE
  v_service uuid;
  v_membership uuid;
  v_season uuid;
BEGIN
  SELECT service_a, membership_a INTO v_service, v_membership FROM points_test_ids;
  SELECT id INTO v_season FROM public.points_seasons
  WHERE service_id = v_service AND ended_at IS NULL;

  IF has_table_privilege(current_user, 'public.points_transactions', 'INSERT')
     OR has_table_privilege(current_user, 'public.points_transactions', 'UPDATE')
     OR has_table_privilege(current_user, 'public.points_transactions', 'DELETE')
     OR has_table_privilege(current_user, 'public.points_seasons', 'INSERT')
     OR has_table_privilege(current_user, 'public.points_seasons', 'UPDATE')
     OR has_table_privilege(current_user, 'public.points_seasons', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated has direct points ledger/season write privileges';
  END IF;

  BEGIN
    INSERT INTO public.points_transactions (
      service_id, service_student_id, season_id, transaction_type,
      points, operation_id
    ) VALUES (
      v_service, v_membership, v_season, 'adjustment', 1, gen_random_uuid()
    );
    RAISE EXCEPTION 'direct ledger insert unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.points_seasons SET ended_at = now()
    WHERE id = v_season;
    RAISE EXCEPTION 'direct season update unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$write_denied$;
RESET ROLE;

-- Structural assertions: restrictive guards, append-only trigger, and no
-- authenticated notebook submission UPDATE/DELETE capability.
DO $catalog_assertions$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_policies
    WHERE schemaname = 'public' AND tablename = 'points_transactions'
      AND policyname = 'points_transactions_read_scope_guard'
      AND permissive = 'RESTRICTIVE'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_policies
    WHERE schemaname = 'public' AND tablename = 'points_seasons'
      AND policyname = 'points_seasons_read_scope_guard'
      AND permissive = 'RESTRICTIVE'
  ) THEN
    RAISE EXCEPTION 'restrictive points read-scope policies are missing';
  END IF;

  IF has_table_privilege('authenticated',
       'public.spiritual_notebook_submissions', 'UPDATE')
     OR has_table_privilege('authenticated',
       'public.spiritual_notebook_submissions', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated can mutate notebook submissions';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_policies
    WHERE schemaname = 'public' AND tablename = 'points_seasons'
      AND policyname = 'points_seasons_read'
      AND qual ILIKE '%is_super_admin%'
  ) THEN
    RAISE EXCEPTION 'points seasons permissive policy omits super-admin access';
  END IF;

  IF has_function_privilege('authenticated',
       'public.reset_points_season(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.reset_points_season(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'reset_points_season execute grants are incorrect';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_trigger
    WHERE tgname = 'points_transactions_immutable'
      AND tgrelid = 'public.points_transactions'::regclass
      AND tgenabled <> 'D'
  ) THEN
    RAISE EXCEPTION 'points ledger immutability trigger is missing or disabled';
  END IF;
END;
$catalog_assertions$;

ROLLBACK;
