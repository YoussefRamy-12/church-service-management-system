-- Points Store Phase 6 printable-card RPC regression tests.
-- Apply the core, POS, analytics, and cards migrations on a disposable DB first.
-- All fixtures are rolled back.

BEGIN;
CREATE TEMP TABLE points_cards_test_ids AS
SELECT gen_random_uuid() AS service_a, gen_random_uuid() AS service_b,
       gen_random_uuid() AS service_c, gen_random_uuid() AS admin_a,
       gen_random_uuid() AS admin_b, gen_random_uuid() AS admin_c,
       gen_random_uuid() AS class_servant, gen_random_uuid() AS student_shared,
       gen_random_uuid() AS student_zero, gen_random_uuid() AS student_other_class,
       gen_random_uuid() AS student_inactive, gen_random_uuid() AS stage_a,
       gen_random_uuid() AS stage_b, gen_random_uuid() AS stage_c,
       gen_random_uuid() AS class_a, gen_random_uuid() AS class_a2,
       gen_random_uuid() AS class_b, gen_random_uuid() AS class_c,
       gen_random_uuid() AS membership_a, gen_random_uuid() AS membership_b,
       gen_random_uuid() AS membership_zero, gen_random_uuid() AS membership_other,
       gen_random_uuid() AS membership_inactive, gen_random_uuid() AS operation_a,
       gen_random_uuid() AS operation_b, gen_random_uuid() AS operation_c,
       gen_random_uuid() AS operation_d, gen_random_uuid() AS operation_e,
       gen_random_uuid() AS operation_f;

INSERT INTO public.services(id,name,church_name,meeting_start_time)
SELECT service_a,'Cards Service A','Test Church','15:00'::time FROM points_cards_test_ids
UNION ALL SELECT service_b,'Cards Service B','Test Church','16:00'::time FROM points_cards_test_ids
UNION ALL SELECT service_c,'Cards Bulk Service','Test Church','17:00'::time FROM points_cards_test_ids;

INSERT INTO auth.users (
 id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at
)
SELECT id,'authenticated','authenticated',id::text || '@cards.invalid','',
       pg_catalog.now(),'{}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()
FROM (
 SELECT admin_a AS id FROM points_cards_test_ids
 UNION ALL SELECT admin_b FROM points_cards_test_ids
 UNION ALL SELECT admin_c FROM points_cards_test_ids
 UNION ALL SELECT class_servant FROM points_cards_test_ids
) actors;

INSERT INTO public.stages(id,service_id,name)
SELECT stage_a,service_a,'Cards Stage A' FROM points_cards_test_ids
UNION ALL SELECT stage_b,service_b,'Cards Stage B' FROM points_cards_test_ids
UNION ALL SELECT stage_c,service_c,'Cards Stage C' FROM points_cards_test_ids;
INSERT INTO public.classes(id,stage_id,service_id,name)
SELECT class_a,stage_a,service_a,'Cards Class A' FROM points_cards_test_ids
UNION ALL SELECT class_a2,stage_a,service_a,'Cards Class A2' FROM points_cards_test_ids
UNION ALL SELECT class_b,stage_b,service_b,'Cards Class B' FROM points_cards_test_ids
UNION ALL SELECT class_c,stage_c,service_c,'Cards Bulk Class' FROM points_cards_test_ids;

INSERT INTO public.servant_profiles (
 auth_user_id,service_id,name,phone,birth_date,work_study,role,
 account_status,stage_id,class_id
)
SELECT admin_a,service_a,'Cards Admin A','01000004001',DATE '1980-01-01',
 'عمل','overall_leader'::public.servant_role,'active'::public.servant_account_status,NULL,NULL
FROM points_cards_test_ids
UNION ALL SELECT admin_b,service_b,'Cards Admin B','01000004002',DATE '1980-01-02',
 'عمل','overall_leader'::public.servant_role,'active'::public.servant_account_status,NULL,NULL
FROM points_cards_test_ids
UNION ALL SELECT admin_c,service_c,'Cards Admin C','01000004003',DATE '1980-01-03',
 'عمل','overall_leader'::public.servant_role,'active'::public.servant_account_status,NULL,NULL
FROM points_cards_test_ids
UNION ALL SELECT class_servant,service_a,'Cards Class Servant','01000004004',DATE '1990-01-01',
 'عمل','class_servant'::public.servant_role,'active'::public.servant_account_status,stage_a,class_a
FROM points_cards_test_ids;

INSERT INTO public.students (
 id,service_id,name,current_class_id,approval_status,birth_date,
 school,grade,enrollment_at,is_deacon
)
SELECT student_shared,service_a,'Shared Student',class_a,'approved'::public.student_approval_status,
 DATE '2012-01-01','Test School','5',pg_catalog.now(),false FROM points_cards_test_ids
UNION ALL SELECT student_zero,service_a,'Zero Points Student',class_a,'approved'::public.student_approval_status,
 DATE '2012-02-01','Test School','5',pg_catalog.now(),false FROM points_cards_test_ids
UNION ALL SELECT student_other_class,service_a,'Other Class Student',class_a2,'approved'::public.student_approval_status,
 DATE '2012-03-01','Test School','5',pg_catalog.now(),false FROM points_cards_test_ids
UNION ALL SELECT student_inactive,service_a,'Inactive Student',class_a,'approved'::public.student_approval_status,
 DATE '2012-04-01','Test School','5',pg_catalog.now(),false FROM points_cards_test_ids;

INSERT INTO public.service_students (
 id,student_id,service_id,class_id,status,enrollment_date,school,grade,is_deacon
)
SELECT membership_a,student_shared,service_a,class_a,'active',pg_catalog.now(),'Test School','5',false FROM points_cards_test_ids
UNION ALL SELECT membership_b,student_shared,service_b,class_b,'active',pg_catalog.now(),'Test School','6',false FROM points_cards_test_ids
UNION ALL SELECT membership_zero,student_zero,service_a,class_a,'active',pg_catalog.now(),'Test School','5',false FROM points_cards_test_ids
UNION ALL SELECT membership_other,student_other_class,service_a,class_a2,'active',pg_catalog.now(),'Test School','5',false FROM points_cards_test_ids
UNION ALL SELECT membership_inactive,student_inactive,service_a,class_a,'inactive',pg_catalog.now(),'Test School','5',false FROM points_cards_test_ids;

-- Service A: earned 100 + adjustment 5; spend 20 - refund 5 = balance 90.
-- Service B has a separate membership wallet: earned 40; spend 10 = balance 30.
INSERT INTO public.points_transactions (
 service_id,service_student_id,season_id,transaction_type,points,
 source_type,source_id,operation_id,description,performed_by
)
SELECT p.service_a,p.membership_a,ps.id,'earn',100,
 'cards_test_earn',pg_catalog.gen_random_uuid(),p.operation_a,'Cards earn A',p.admin_a
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_a AND ps.ended_at IS NULL
UNION ALL SELECT p.service_a,p.membership_a,ps.id,'adjustment',5,
 NULL,NULL,p.operation_b,'Cards adjustment A',p.admin_a
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_a AND ps.ended_at IS NULL
UNION ALL SELECT p.service_a,p.membership_a,ps.id,'spend',20,
 NULL,NULL,p.operation_c,'Cards spend A',p.admin_a
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_a AND ps.ended_at IS NULL
UNION ALL SELECT p.service_a,p.membership_a,ps.id,'refund',5,
 'points_spend_refund',pg_catalog.gen_random_uuid(),p.operation_d,'Cards refund A',p.admin_a
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_a AND ps.ended_at IS NULL
UNION ALL SELECT p.service_b,p.membership_b,ps.id,'earn',40,
 'cards_test_earn',pg_catalog.gen_random_uuid(),p.operation_e,'Cards earn B',p.admin_b
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_b AND ps.ended_at IS NULL
UNION ALL SELECT p.service_b,p.membership_b,ps.id,'spend',10,
 NULL,NULL,p.operation_f,'Cards spend B',p.admin_b
FROM points_cards_test_ids p JOIN public.points_seasons ps ON ps.service_id=p.service_b AND ps.ended_at IS NULL;

-- 301 active students in a single class prove the server-side limit.
CREATE TEMP TABLE points_cards_bulk_ids(student_id uuid PRIMARY KEY,membership_id uuid NOT NULL);
INSERT INTO points_cards_bulk_ids
SELECT pg_catalog.gen_random_uuid(),pg_catalog.gen_random_uuid()
FROM pg_catalog.generate_series(1,301);
INSERT INTO public.students (
 id,service_id,name,current_class_id,approval_status,birth_date,
 school,grade,enrollment_at,is_deacon
)
SELECT b.student_id,p.service_c,'Bulk Student ' || b.student_id::text,p.class_c,
 'approved'::public.student_approval_status,DATE '2012-01-01',
 'Test School','5',pg_catalog.now(),false
FROM points_cards_bulk_ids b CROSS JOIN points_cards_test_ids p;
INSERT INTO public.service_students (
 id,student_id,service_id,class_id,status,enrollment_date,school,grade,is_deacon
)
SELECT b.membership_id,b.student_id,p.service_c,p.class_c,'active',
 pg_catalog.now(),'Test School','5',false
FROM points_cards_bulk_ids b CROSS JOIN points_cards_test_ids p;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $admin_cards$
DECLARE v_shared record; v_zero record; v_count integer;
BEGIN
 SELECT * INTO v_shared FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids))
 WHERE student_id=(SELECT student_shared FROM points_cards_test_ids);
 IF NOT FOUND OR v_shared.balance<>90 OR v_shared.earned_total<>105
    OR v_shared.class_name<>'Cards Class A' OR v_shared.as_of IS NULL
    OR v_shared.as_of_date_cairo IS DISTINCT FROM
       pg_catalog.to_char(pg_catalog.now() AT TIME ZONE 'Africa/Cairo', 'DD/MM/YYYY') THEN
   RAISE EXCEPTION 'incorrect service-A card values: %',v_shared;
 END IF;
 SELECT * INTO v_zero FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_zero FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_zero.balance<>0 OR v_zero.earned_total<>0
    OR v_zero.as_of_date_cairo !~ '^[0-9]{2}/[0-9]{2}/[0-9]{4}$' THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
 THEN
   RAISE EXCEPTION 'zero-point student omitted or nonzero: %',v_zero;
 END IF;
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>3 THEN RAISE EXCEPTION 'expected 3 active rows, got %',v_count; END IF;
END;
$admin_cards$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT class_servant::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT class_servant::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $class_scope$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids));
 IF v_count<>2 THEN RAISE EXCEPTION 'class servant expected 2 class-A rows, got %',v_count; END IF;
 IF EXISTS (
  SELECT 1 FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids)) r
  WHERE r.student_id=(SELECT student_other_class FROM points_cards_test_ids)
 ) THEN RAISE EXCEPTION 'class servant received another class'; END IF;
END;
$class_scope$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_b::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_b::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $wrong_service$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_a FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_wrong_service';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_wrong_service' OR SQLERRM<>'service_access_denied' THEN RAISE; END IF;
 END;
END;
$wrong_service$;
DO $multi_service$
DECLARE v_row record;
BEGIN
 SELECT * INTO v_row FROM public.get_points_cards_data(
  (SELECT service_b FROM points_cards_test_ids),NULL,
  ARRAY[(SELECT student_shared FROM points_cards_test_ids)]);
 IF NOT FOUND OR v_row.balance<>30 OR v_row.earned_total<>40 THEN
  RAISE EXCEPTION 'service-B membership wallet incorrect: %',v_row;
 END IF;
END;
$multi_service$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_c::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_c::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $student_limit$
BEGIN
 BEGIN
  PERFORM * FROM public.get_points_cards_data((SELECT service_c FROM points_cards_test_ids));
  RAISE EXCEPTION 'TEST_ASSERTION_FAILED_limit';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='TEST_ASSERTION_FAILED_limit' OR SQLERRM<>'points_cards_student_limit_exceeded' THEN RAISE; END IF;
 END;
END;
$student_limit$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_a::text FROM points_cards_test_ids),true);
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
 'sub',(SELECT admin_a::text FROM points_cards_test_ids),'role','authenticated')::text,true);
DO $intersect$
DECLARE v_count integer;
BEGIN
 SELECT pg_catalog.count(*) INTO v_count FROM public.get_points_cards_data(
  (SELECT service_a FROM points_cards_test_ids),
  (SELECT class_a FROM points_cards_test_ids),
  ARRAY[(SELECT student_other_class FROM points_cards_test_ids)]);
 IF v_count<>0 THEN RAISE EXCEPTION 'class and student filters did not intersect'; END IF;
END;
$intersect$;

RESET ROLE;
ROLLBACK;
