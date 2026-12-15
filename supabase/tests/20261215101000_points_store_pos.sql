-- Points Store Phase 2 POS regression tests.
-- Run only on a disposable local Supabase database after applying:
--   20261215090000_points_store_core.sql
--   20261215100000_points_store_pos.sql
-- This script rolls back every fixture.
--
-- MANUAL TWO-SESSION CONCURRENCY TEST (run against a disposable DB after setup):
--   1. Create an active service membership with exactly 100 points in its open season.
--   2. Grant two active servants POS operator access to that service.
--   3. In psql session A, execute:
--        BEGIN;
--        SELECT public.pos_spend_points('<service-uuid>', '<student-uuid>', 80,
--                                       '<unique-operation-uuid-A>', 'race A');
--        -- Leave the transaction open here.
--   4. In psql session B, execute:
--        SELECT public.pos_spend_points('<service-uuid>', '<student-uuid>', 70,
--                                       '<unique-operation-uuid-B>', 'race B');
--        -- This call must wait for session A's membership-row lock.
--   5. COMMIT session A. Session B must then fail with insufficient_points.
--   6. Verify the open-season wallet balance is 20 and exactly one spend row exists.
--   The membership FOR UPDATE lock is the serialization point; the season
--   FOR SHARE lock also prevents a reset from closing the season mid-spend.

BEGIN;

CREATE TEMP TABLE points_pos_test_ids AS
SELECT
  gen_random_uuid() AS service_a,
  gen_random_uuid() AS service_b,
  gen_random_uuid() AS student_a,
  gen_random_uuid() AS student_b,
  gen_random_uuid() AS admin_a,
  gen_random_uuid() AS admin_b,
  gen_random_uuid() AS cashier_a,
  gen_random_uuid() AS cashier_b,
  gen_random_uuid() AS cashier_revoked,
  gen_random_uuid() AS outsider,
  gen_random_uuid() AS stage_a,
  gen_random_uuid() AS stage_b,
  gen_random_uuid() AS class_cashier_a,
  gen_random_uuid() AS class_student_a,
  gen_random_uuid() AS class_student_b,
  gen_random_uuid() AS membership_a,
  gen_random_uuid() AS membership_b,
  gen_random_uuid() AS spend_operation_a,
  gen_random_uuid() AS spend_operation_b,
  gen_random_uuid() AS spend_operation_exact,
  gen_random_uuid() AS spend_operation_admin,
  gen_random_uuid() AS spend_operation_reset,
  gen_random_uuid() AS refund_operation_a,
  gen_random_uuid() AS old_spend_cashier_id,
  gen_random_uuid() AS old_spend_admin_id,
  NULL::uuid AS seed_transaction_a,
  NULL::uuid AS spend_transaction_a,
  NULL::uuid AS spend_transaction_b,
  NULL::uuid AS spend_transaction_exact,
  NULL::uuid AS spend_transaction_admin,
  NULL::uuid AS spend_transaction_reset,
  NULL::uuid AS old_spend_cashier,
  NULL::uuid AS old_spend_admin,
  NULL::uuid AS refund_transaction_a;

GRANT SELECT, UPDATE ON points_pos_test_ids TO authenticated, service_role;

INSERT INTO public.services (id, name, church_name, meeting_start_time)
SELECT service_a, 'POS Test A', 'Test Church', '15:00'::time FROM points_pos_test_ids
UNION ALL
SELECT service_b, 'POS Test B', 'Test Church', '16:00'::time FROM points_pos_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated',
       id::text || '@pos.invalid', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()
FROM (
  SELECT admin_a AS id FROM points_pos_test_ids
  UNION ALL SELECT admin_b FROM points_pos_test_ids
  UNION ALL SELECT cashier_a FROM points_pos_test_ids
  UNION ALL SELECT cashier_b FROM points_pos_test_ids
  UNION ALL SELECT cashier_revoked FROM points_pos_test_ids
  UNION ALL SELECT outsider FROM points_pos_test_ids
) actors;

INSERT INTO public.stages (id, service_id, name)
SELECT stage_a, service_a, 'POS Stage A' FROM points_pos_test_ids
UNION ALL
SELECT stage_b, service_b, 'POS Stage B' FROM points_pos_test_ids;

INSERT INTO public.classes (id, stage_id, service_id, name)
SELECT class_cashier_a, stage_a, service_a, 'Cashier Assignment' FROM points_pos_test_ids
UNION ALL
SELECT class_student_a, stage_a, service_a, 'Student Class A' FROM points_pos_test_ids
UNION ALL
SELECT class_student_b, stage_b, service_b, 'Student Class B' FROM points_pos_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT admin_a, service_a, 'POS Admin A', '01000002001', '1980-01-01',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_pos_test_ids
UNION ALL
SELECT admin_b, service_b, 'POS Admin B', '01000002002', '1980-01-02',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM points_pos_test_ids
UNION ALL
SELECT cashier_a, service_a, 'POS Cashier A', '01000002003', '1990-01-01',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, NULL, class_cashier_a
FROM points_pos_test_ids
UNION ALL
SELECT cashier_b, service_a, 'POS Cashier B', '01000002004', '1990-01-02',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, NULL, class_cashier_a
FROM points_pos_test_ids
UNION ALL
SELECT cashier_revoked, service_a, 'POS Cashier Revoked', '01000002005', '1990-01-03',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, NULL, class_cashier_a
FROM points_pos_test_ids;

INSERT INTO public.students (
  id, service_id, name, current_class_id, approval_status,
  birth_date, school, grade, enrollment_at, is_deacon
)
SELECT student_a, service_a, 'POS Student A', class_student_a,
       'approved'::public.student_approval_status,
       DATE '2012-01-01', 'Test School', '5', now(), false
FROM points_pos_test_ids
UNION ALL
SELECT student_b, service_b, 'POS Student B', class_student_b,
       'approved'::public.student_approval_status,
       DATE '2012-02-01', 'Test School', '6', now(), false
FROM points_pos_test_ids;

INSERT INTO public.service_students (
  id, student_id, service_id, class_id, status, enrollment_date,
  school, grade, is_deacon
)
SELECT membership_a, student_a, service_a, class_student_a, 'active',
       now(), 'Test School', '5', false
FROM points_pos_test_ids
UNION ALL
SELECT membership_b, student_b, service_b, class_student_b, 'active',
       now(), 'Test School', '6', false
FROM points_pos_test_ids;

-- Seed a 100-point balance per service wallet. The service trigger has already
-- created one open season per service.
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  source_type, source_id, operation_id, description
)
SELECT p.service_a, p.membership_a, ps.id, 'earn', 100,
       'pos_test_seed', gen_random_uuid(), gen_random_uuid(), 'POS test seed'
FROM points_pos_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
UNION ALL
SELECT p.service_b, p.membership_b, ps.id, 'earn', 100,
       'pos_test_seed', gen_random_uuid(), gen_random_uuid(), 'POS test seed'
FROM points_pos_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_b AND ps.ended_at IS NULL;

UPDATE points_pos_test_ids
SET seed_transaction_a = (
  SELECT pt.id FROM public.points_transactions pt
  WHERE pt.service_id = (SELECT service_a FROM points_pos_test_ids)
    AND pt.source_type = 'pos_test_seed'
);

-- Overall admins grant operator access; a revoked row remains as audit history.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT admin_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
SELECT public.grant_points_store_operator(service_a, cashier_a) FROM points_pos_test_ids;
SELECT public.grant_points_store_operator(service_a, cashier_a) FROM points_pos_test_ids;
DO $one_active_operator$
BEGIN
  IF (
    SELECT count(*) FROM public.points_store_operators pso
    WHERE pso.service_id = (SELECT service_a FROM points_pos_test_ids)
      AND pso.user_id = (SELECT cashier_a FROM points_pos_test_ids)
      AND pso.revoked_at IS NULL
  ) <> 1 THEN
    RAISE EXCEPTION 'grant retry created multiple active operator rows';
  END IF;
END;
$one_active_operator$;
SELECT public.grant_points_store_operator(service_a, cashier_b) FROM points_pos_test_ids;
SELECT public.grant_points_store_operator(service_a, cashier_revoked) FROM points_pos_test_ids;
DO $invalid_target$
BEGIN
  BEGIN
    PERFORM public.grant_points_store_operator(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT outsider FROM points_pos_test_ids)
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_servant_grant_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_servant_grant_succeeded'
       OR SQLERRM <> 'target_must_be_active_servant_in_service' THEN RAISE; END IF;
  END;
END;
$invalid_target$;
SELECT public.revoke_points_store_operator(service_a, cashier_revoked) FROM points_pos_test_ids;
DO $revocation_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.points_store_operators pso
    WHERE pso.service_id = (SELECT service_a FROM points_pos_test_ids)
      AND pso.user_id = (SELECT cashier_revoked FROM points_pos_test_ids)
      AND pso.revoked_at IS NOT NULL
      AND pso.revoked_by = (SELECT admin_a FROM points_pos_test_ids)
  ) THEN
    RAISE EXCEPTION 'operator revocation audit fields were not stored';
  END IF;
END;
$revocation_audit$;
DO $admin_operator_visibility$
BEGIN
  IF (
    SELECT count(*) FROM public.points_store_operators
    WHERE service_id = (SELECT service_a FROM points_pos_test_ids)
  ) <> 3 THEN
    RAISE EXCEPTION 'overall service admin cannot read all operator audit rows';
  END IF;
END;
$admin_operator_visibility$;
RESET ROLE;

-- A non-operator cannot use lookup or spend.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT outsider::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT outsider::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $non_operator$
DECLARE
  v_service uuid; v_student uuid;
BEGIN
  SELECT service_a, student_a INTO v_service, v_student FROM points_pos_test_ids;
  BEGIN
    PERFORM public.pos_lookup_student(v_service, v_student);
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_operator_lookup_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_operator_lookup_succeeded'
       OR SQLERRM <> 'points_store_access_denied' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.pos_spend_points(v_service, v_student, 1, gen_random_uuid(), NULL);
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_operator_spend_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_operator_spend_succeeded'
       OR SQLERRM <> 'points_store_access_denied' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.grant_points_store_operator(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT cashier_revoked FROM points_pos_test_ids)
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_admin_grant_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_admin_grant_succeeded'
       OR SQLERRM <> 'points_store_operator_grant_not_authorized' THEN RAISE; END IF;
  END;
END;
$non_operator$;
RESET ROLE;

-- Revoked operators immediately lose POS access.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_revoked::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_revoked::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $revoked_operator$
DECLARE v_service uuid; v_student uuid;
BEGIN
  SELECT service_a, student_a INTO v_service, v_student FROM points_pos_test_ids;
  BEGIN
    PERFORM public.pos_lookup_student(v_service, v_student);
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_revoked_operator_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_revoked_operator_succeeded'
       OR SQLERRM <> 'points_store_access_denied' THEN RAISE; END IF;
  END;
END;
$revoked_operator$;
RESET ROLE;

-- An operator in service A cannot operate on a service B wallet.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $cross_service$
DECLARE v_service uuid; v_student uuid;
BEGIN
  SELECT service_b, student_b INTO v_service, v_student FROM points_pos_test_ids;
  BEGIN
    PERFORM public.pos_lookup_student(v_service, v_student);
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_cross_service_lookup_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_cross_service_lookup_succeeded'
       OR SQLERRM <> 'points_store_access_denied' THEN RAISE; END IF;
  END;
END;
$cross_service$;

-- An operator is not an administrator and cannot grant POS access to another servant.
DO $operator_cannot_grant$
BEGIN
  BEGIN
    PERFORM public.grant_points_store_operator(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT cashier_revoked FROM points_pos_test_ids)
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_operator_granted_another';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_operator_granted_another'
       OR SQLERRM <> 'points_store_operator_grant_not_authorized' THEN RAISE; END IF;
  END;
END;
$operator_cannot_grant$;

-- POS permission does not broaden existing class-scoped student or ledger reads.
-- This cashier is assigned to Cashier Assignment, while the wallet is in Student Class A.
DO $no_data_read$
DECLARE
  v_student uuid; v_membership uuid; v_students bigint; v_ledger bigint;
BEGIN
  SELECT student_a, membership_a INTO v_student, v_membership FROM points_pos_test_ids;
  SELECT count(*) INTO v_students FROM public.students WHERE id = v_student;
  SELECT count(*) INTO v_ledger FROM public.points_transactions
  WHERE service_student_id = v_membership;
  IF v_students <> 0 OR v_ledger <> 0 THEN
    RAISE EXCEPTION 'POS operator received out-of-class direct reads: students %, ledger %',
      v_students, v_ledger;
  END IF;
END;
$no_data_read$;
RESET ROLE;

-- Lookup exposes exactly four approved fields, no phone, birth date, or identity data.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $lookup_shape$
DECLARE v_result jsonb;
BEGIN
  SELECT public.pos_lookup_student(service_a, student_a)
  INTO v_result FROM points_pos_test_ids;
  IF (SELECT count(*) FROM jsonb_object_keys(v_result)) <> 4
     OR NOT (v_result ?& ARRAY['balance','class_name','display_name','membership_status'])
     OR (v_result ?| ARRAY['phone','birth_date','student_id','service_id']) THEN
    RAISE EXCEPTION 'POS lookup returned unexpected keys: %', v_result;
  END IF;
  IF v_result ->> 'display_name' <> 'POS Student A'
     OR v_result ->> 'class_name' <> 'Student Class A'
     OR v_result ->> 'membership_status' <> 'active'
     OR (v_result ->> 'balance')::bigint <> 100 THEN
    RAISE EXCEPTION 'POS lookup returned unexpected values: %', v_result;
  END IF;
  IF (SELECT count(*) FROM public.points_store_operators
      WHERE service_id = (SELECT service_a FROM points_pos_test_ids)) <> 1 THEN
    RAISE EXCEPTION 'operator can read rows belonging to other operators';
  END IF;
END;
$lookup_shape$;

-- The undo RPC rejects a valid ledger row that is not a spend.
DO $non_spend_undo$
BEGIN
  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT seed_transaction_a FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_spend_undo_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_spend_undo_succeeded'
       OR SQLERRM <> 'transaction_is_not_a_spend' THEN RAISE; END IF;
  END;
END;
$non_spend_undo$;

-- First cashier spend: 80 points from 100 leaves 20.
DO $spend_once$
DECLARE v_result jsonb;
BEGIN
  SELECT public.pos_spend_points(
    service_a, student_a, 80, spend_operation_a, 'Sale A'
  ) INTO v_result FROM points_pos_test_ids;
  UPDATE points_pos_test_ids
  SET spend_transaction_a = (v_result ->> 'transaction_id')::uuid;
  IF (v_result ->> 'new_balance')::bigint <> 20
     OR v_result ->> 'student_display_name' <> 'POS Student A' THEN
    RAISE EXCEPTION 'unexpected first spend result: %', v_result;
  END IF;
END;
$spend_once$;

-- Same operation/student/amount/user returns the original transaction and balance.
DO $spend_replay$
DECLARE v_result jsonb; v_original uuid;
BEGIN
  SELECT spend_transaction_a INTO v_original FROM points_pos_test_ids;
  SELECT public.pos_spend_points(
    service_a, student_a, 80, spend_operation_a, 'Different retry note'
  ) INTO v_result FROM points_pos_test_ids;
  IF (v_result ->> 'transaction_id')::uuid <> v_original
     OR (v_result ->> 'new_balance')::bigint <> 20 THEN
    RAISE EXCEPTION 'spend replay did not return original result: %', v_result;
  END IF;
  IF (SELECT count(*) FROM public.points_transactions
      WHERE service_id = (SELECT service_a FROM points_pos_test_ids)
        AND operation_id = (SELECT spend_operation_a FROM points_pos_test_ids)) <> 1 THEN
    RAISE EXCEPTION 'spend replay inserted a duplicate row';
  END IF;
END;
$spend_replay$;

-- Reusing the operation ID with a different amount is rejected.
DO $operation_conflict$
BEGIN
  BEGIN
    PERFORM public.pos_spend_points(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT student_a FROM points_pos_test_ids),
      70,
      (SELECT spend_operation_a FROM points_pos_test_ids),
      'Different amount'
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_operation_id_conflict_missing';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_operation_id_conflict_missing'
       OR SQLERRM <> 'operation_id_conflict' THEN RAISE; END IF;
  END;
END;
$operation_conflict$;

-- Insufficient balance is rejected, while spending the exact remaining balance works.
DO $insufficient$
BEGIN
  BEGIN
    PERFORM public.pos_spend_points(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT student_a FROM points_pos_test_ids),
      70, gen_random_uuid(), 'Too many points'
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_insufficient_balance_accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_insufficient_balance_accepted'
       OR SQLERRM <> 'insufficient_points' THEN RAISE; END IF;
  END;
END;
$insufficient$;

DO $exact_balance$
DECLARE v_result jsonb;
BEGIN
  SELECT public.pos_spend_points(
    service_a, student_a, 20, spend_operation_exact, 'Exact balance'
  ) INTO v_result FROM points_pos_test_ids;
  UPDATE points_pos_test_ids
  SET spend_transaction_exact = (v_result ->> 'transaction_id')::uuid;
  IF (v_result ->> 'new_balance')::bigint <> 0 THEN
    RAISE EXCEPTION 'exact-balance spend should leave zero: %', v_result;
  END IF;
END;
$exact_balance$;

-- The cashier cannot access a student UUID with no membership in this service.
DO $non_member$
BEGIN
  BEGIN
    PERFORM public.pos_lookup_student(
      (SELECT service_a FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_member_lookup_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_member_lookup_succeeded'
       OR SQLERRM <> 'student_not_member_of_service' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.pos_spend_points(
      (SELECT service_a FROM points_pos_test_ids),
      gen_random_uuid(),
      1,
      gen_random_uuid(),
      'Non-member'
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_non_member_spend_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_non_member_spend_succeeded'
       OR SQLERRM <> 'student_not_member_of_service' THEN RAISE; END IF;
  END;
END;
$non_member$;

-- Inactive memberships cannot be looked up or spent.
RESET ROLE;
UPDATE public.service_students
SET status = 'inactive'
WHERE id = (SELECT membership_a FROM points_pos_test_ids);
DO $inactive_member$
BEGIN
  BEGIN
    PERFORM public.pos_lookup_student(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT student_a FROM points_pos_test_ids)
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_inactive_lookup_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_inactive_lookup_succeeded'
       OR SQLERRM <> 'student_not_active_member' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.pos_spend_points(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT student_a FROM points_pos_test_ids),
      1, gen_random_uuid(), 'Inactive member'
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_inactive_spend_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_inactive_spend_succeeded'
       OR SQLERRM <> 'student_not_active_member' THEN RAISE; END IF;
  END;
END;
$inactive_member$;
RESET ROLE;
UPDATE public.service_students
SET status = 'active'
WHERE id = (SELECT membership_a FROM points_pos_test_ids);

-- A different active POS cashier cannot undo another cashier's sale.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_b::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_b::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $different_cashier$
BEGIN
  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT spend_transaction_a FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_different_cashier_undo_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_different_cashier_undo_succeeded'
       OR SQLERRM <> 'only_original_cashier_or_service_admin_can_undo' THEN RAISE; END IF;
  END;
END;
$different_cashier$;
RESET ROLE;

-- Original cashier can undo once.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true); An identical retry returns the same refund;
-- a second undo with another operation ID is blocked by the unique source key.
DO $cashier_undo$
DECLARE v_result jsonb; v_replay jsonb; v_refund uuid;
BEGIN
  SELECT public.pos_undo_spend(
    service_a, spend_transaction_a, refund_operation_a
  ) INTO v_result FROM points_pos_test_ids;
  v_refund := (v_result ->> 'transaction_id')::uuid;
  UPDATE points_pos_test_ids SET refund_transaction_a = v_refund;

  SELECT public.pos_undo_spend(
    service_a, spend_transaction_a, refund_operation_a
  ) INTO v_replay FROM points_pos_test_ids;

  IF (v_replay ->> 'transaction_id')::uuid <> v_refund
     OR (v_replay ->> 'new_balance')::bigint <> 80 THEN
    RAISE EXCEPTION 'undo retry did not return original refund: %', v_replay;
  END IF;

  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT spend_transaction_a FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_second_undo_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_second_undo_succeeded'
       OR SQLERRM <> 'spend_already_refunded' THEN RAISE; END IF;
  END;
END;
$cashier_undo$;
RESET ROLE;

-- Seed a real transaction by cashier B so cashier A's history isolation check
-- proves that another operator's rows are excluded rather than merely absent.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_b::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_b::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $other_cashier_spend$
DECLARE v_result jsonb;
BEGIN
  SELECT public.pos_spend_points(
    service_a, student_a, 1, spend_operation_b, 'Cashier B history isolation'
  ) INTO v_result FROM points_pos_test_ids;
  UPDATE points_pos_test_ids
  SET spend_transaction_b = (v_result ->> 'transaction_id')::uuid;
END;
$other_cashier_spend$;
RESET ROLE;

-- Admin may undo any cashier's spend. Seed an old spend row to prove that admin
-- bypasses the cashier's ten-minute window; its ledger row remains append-only.
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  operation_id, description, metadata, performed_by, created_at
)
SELECT p.service_a, p.membership_a, ps.id, 'spend', 5,
       p.old_spend_admin_id, 'Old POS spend for admin undo',
       jsonb_build_object('student_id', p.student_a, 'student_name', 'POS Student A',
                          'balance_after', 75),
       p.cashier_a, pg_catalog.clock_timestamp() - interval '11 minutes'
FROM points_pos_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL
RETURNING id;

UPDATE points_pos_test_ids
SET old_spend_admin = (
  SELECT pt.id FROM public.points_transactions pt
  WHERE pt.operation_id = (SELECT old_spend_admin_id FROM points_pos_test_ids)
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT admin_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $admin_undo$
BEGIN
  PERFORM public.pos_undo_spend(
    (SELECT service_a FROM points_pos_test_ids),
    (SELECT old_spend_admin FROM points_pos_test_ids),
    gen_random_uuid()
  );
END;
$admin_undo$;
RESET ROLE;

-- Original cashier cannot undo a spend older than the named 10-minute window.
INSERT INTO public.points_transactions (
  service_id, service_student_id, season_id, transaction_type, points,
  operation_id, description, metadata, performed_by, created_at
)
SELECT p.service_a, p.membership_a, ps.id, 'spend', 5,
       p.old_spend_cashier_id, 'Old POS spend for cashier timeout',
       jsonb_build_object('student_id', p.student_a, 'student_name', 'POS Student A',
                          'balance_after', 70),
       p.cashier_a, pg_catalog.clock_timestamp() - interval '11 minutes'
FROM points_pos_test_ids p
JOIN public.points_seasons ps ON ps.service_id = p.service_a AND ps.ended_at IS NULL;

UPDATE points_pos_test_ids
SET old_spend_cashier = (
  SELECT pt.id FROM public.points_transactions pt
  WHERE pt.operation_id = (SELECT old_spend_cashier_id FROM points_pos_test_ids)
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $cashier_timeout$
BEGIN
  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT old_spend_cashier FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_expired_cashier_undo_succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_expired_cashier_undo_succeeded'
       OR SQLERRM <> 'pos_undo_window_expired' THEN RAISE; END IF;
  END;
END;
$cashier_timeout$;

-- The caller's POS history includes only that caller's own spend/refund rows,
-- with server-derived refund linkage and status that survives a fresh request.
DO $my_history$
DECLARE
  v_count bigint;
  v_spend_refunded boolean;
  v_refund_source_id uuid;
  v_refund_is_refunded boolean;
  v_unreturned_spend_refunded boolean;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_my_pos_transactions(
    (SELECT service_a FROM points_pos_test_ids), 500
  );
  IF v_count = 0 OR v_count > 50 THEN
    RAISE EXCEPTION 'caller POS history limit/contents invalid: %', v_count;
  END IF;

  SELECT history.is_refunded INTO v_spend_refunded
  FROM public.get_my_pos_transactions(
    (SELECT service_a FROM points_pos_test_ids), 50
  ) history
  WHERE history.transaction_id = (
    SELECT spend_transaction_a FROM points_pos_test_ids
  );
  IF v_spend_refunded IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'refunded spend must be marked is_refunded=true';
  END IF;

  SELECT history.source_id, history.is_refunded
  INTO v_refund_source_id, v_refund_is_refunded
  FROM public.get_my_pos_transactions(
    (SELECT service_a FROM points_pos_test_ids), 50
  ) history
  WHERE history.transaction_id = (
    SELECT refund_transaction_a FROM points_pos_test_ids
  );
  IF v_refund_source_id IS DISTINCT FROM (
       SELECT spend_transaction_a FROM points_pos_test_ids
     ) OR v_refund_is_refunded IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'refund history must expose its original spend source_id and is_refunded=false';
  END IF;

  SELECT history.is_refunded INTO v_unreturned_spend_refunded
  FROM public.get_my_pos_transactions(
    (SELECT service_a FROM points_pos_test_ids), 50
  ) history
  WHERE history.transaction_id = (
    SELECT old_spend_cashier FROM points_pos_test_ids
  );
  IF v_unreturned_spend_refunded IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'unrefunded spend must be marked is_refunded=false';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.get_my_pos_transactions(
      (SELECT service_a FROM points_pos_test_ids), 50
    ) history
    WHERE history.transaction_id = (
      SELECT spend_transaction_b FROM points_pos_test_ids
    )
  ) THEN
    RAISE EXCEPTION 'cashier A history exposed cashier B transaction';
  END IF;
END;
$my_history$;
RESET ROLE;

-- Another operator sees no history for transactions they did not perform.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_b::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_b::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $other_cashier_history$
DECLARE v_count bigint;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_my_pos_transactions(
    (SELECT service_a FROM points_pos_test_ids), 50
  );
  IF v_count <> 1 OR NOT EXISTS (
    SELECT 1
    FROM public.get_my_pos_transactions(
      (SELECT service_a FROM points_pos_test_ids), 50
    ) history
    WHERE history.transaction_id = (
      SELECT spend_transaction_b FROM points_pos_test_ids
    )
  ) THEN
    RAISE EXCEPTION 'cashier B history did not contain only its own transaction';
  END IF;
END;
$other_cashier_history$;
RESET ROLE;

-- Prepare an unrefunded spend, close its season as service_role, and verify that
-- neither cashier nor service admin can undo a spend from a closed season.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $reset_spend$
DECLARE v_result jsonb;
BEGIN
  SELECT public.pos_spend_points(
    service_a, student_a, 10, spend_operation_reset, 'Before season reset'
  ) INTO v_result FROM points_pos_test_ids;
  UPDATE points_pos_test_ids
  SET spend_transaction_reset = (v_result ->> 'transaction_id')::uuid;
END;
$reset_spend$;
RESET ROLE;

SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SELECT public.reset_points_season(service_a) FROM points_pos_test_ids;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT cashier_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT cashier_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $closed_season_cashier$
BEGIN
  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT spend_transaction_reset FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_cashier_undid_closed_season';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_cashier_undid_closed_season'
       OR SQLERRM <> 'spend_season_is_closed' THEN RAISE; END IF;
  END;
END;
$closed_season_cashier$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT admin_a::text FROM points_pos_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT admin_a::text FROM points_pos_test_ids),
                     'role', 'authenticated')::text, true);
DO $closed_season_admin$
BEGIN
  BEGIN
    PERFORM public.pos_undo_spend(
      (SELECT service_a FROM points_pos_test_ids),
      (SELECT spend_transaction_reset FROM points_pos_test_ids),
      gen_random_uuid()
    );
    RAISE EXCEPTION 'TEST_ASSERTION_FAILED_admin_undid_closed_season';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_ASSERTION_FAILED_admin_undid_closed_season'
       OR SQLERRM <> 'spend_season_is_closed' THEN RAISE; END IF;
  END;
END;
$closed_season_admin$;

-- Authenticated users cannot write the operator table or the immutable ledger.
DO $write_privileges$
BEGIN
  IF NOT has_table_privilege('authenticated', 'public.points_store_operators', 'SELECT')
     OR has_table_privilege('authenticated', 'public.points_store_operators', 'INSERT')
     OR has_table_privilege('authenticated', 'public.points_store_operators', 'UPDATE')
     OR NOT has_function_privilege('authenticated',
       'public.pos_spend_points(uuid,uuid,integer,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.pos_spend_points(uuid,uuid,integer,uuid,text)', 'EXECUTE')
     OR has_function_privilege('service_role',
       'public.pos_spend_points(uuid,uuid,integer,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'private.can_operate_points_store(uuid)', 'EXECUTE')
     OR has_table_privilege('authenticated', 'public.points_transactions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.points_transactions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.points_transactions', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated direct write privilege unexpectedly granted';
  END IF;
END;
$write_privileges$;
RESET ROLE;

ROLLBACK;
