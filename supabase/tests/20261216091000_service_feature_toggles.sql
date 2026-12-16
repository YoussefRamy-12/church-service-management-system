-- Service feature toggle authorization, dependency, RPC, and seed tests.
-- Run on a disposable local Supabase database after the feature migration.
-- All fixtures are rolled back; this file does not apply migrations.
BEGIN;
CREATE TEMP TABLE feature_test_ids AS SELECT gen_random_uuid() service_id, gen_random_uuid() seeded_service_id, gen_random_uuid() super_admin_id, gen_random_uuid() leader_id, gen_random_uuid() stage_id, gen_random_uuid() class_id, gen_random_uuid() student_id, gen_random_uuid() membership_id, gen_random_uuid() lesson_id;
DO $backfill$
BEGIN
  IF EXISTS (SELECT s.id FROM public.services s LEFT JOIN public.service_features sf ON sf.service_id=s.id GROUP BY s.id HAVING count(sf.feature_key)<>10) THEN
    RAISE EXCEPTION 'service_features_backfill_incomplete';
  END IF;
END;
$backfill$;
INSERT INTO public.services(id,name,church_name,meeting_start_time)
SELECT service_id,'Feature Test Service','Test Church','15:00'::time FROM feature_test_ids
UNION ALL SELECT seeded_service_id,'Feature Seed Service','Test Church','15:00'::time FROM feature_test_ids;
DO $seed$
BEGIN
 IF (SELECT count(*) FROM public.service_features WHERE service_id=(SELECT seeded_service_id FROM feature_test_ids))<>10 THEN RAISE EXCEPTION 'service_features_insert_trigger_failed'; END IF;
 IF EXISTS(SELECT 1 FROM public.service_features WHERE service_id=(SELECT seeded_service_id FROM feature_test_ids) AND NOT enabled) THEN RAISE EXCEPTION 'new_service_features_must_default_on'; END IF;
END;
$seed$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT super_admin_id,'authenticated','authenticated',super_admin_id::text||'@features.invalid','',now(),'{}'::jsonb,'{}'::jsonb,now(),now() FROM feature_test_ids
UNION ALL SELECT leader_id,'authenticated','authenticated',leader_id::text||'@features.invalid','',now(),'{}'::jsonb,'{}'::jsonb,now(),now() FROM feature_test_ids;
INSERT INTO public.system_administrators(auth_user_id,status) SELECT super_admin_id,'active' FROM feature_test_ids;
INSERT INTO public.stages(id,service_id,name) SELECT stage_id,service_id,'Feature Test Stage' FROM feature_test_ids;
INSERT INTO public.classes(id,stage_id,service_id,name) SELECT class_id,stage_id,service_id,'Feature Test Class' FROM feature_test_ids;
INSERT INTO public.servant_profiles(auth_user_id,service_id,name,phone,birth_date,work_study,role,account_status,stage_id,class_id)
SELECT leader_id,service_id,'Feature Test Leader','01000009991',DATE '1980-01-01','عمل','overall_leader'::public.servant_role,'active'::public.servant_account_status,NULL,NULL FROM feature_test_ids;
INSERT INTO public.students(id,service_id,name,current_class_id,approval_status)
SELECT student_id,service_id,'Feature Test Student',class_id,'approved'::public.student_approval_status FROM feature_test_ids;
INSERT INTO public.service_students(id,student_id,service_id,class_id,status)
SELECT membership_id,student_id,service_id,class_id,'active' FROM feature_test_ids;
INSERT INTO public.weekly_lessons(id,service_id,stage_id,week_start,storage_path,file_name,uploaded_by)
SELECT lesson_id,service_id,stage_id,DATE '2026-12-14','feature-test/lesson.pdf','lesson.pdf',leader_id FROM feature_test_ids;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT super_admin_id::text FROM feature_test_ids),true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT super_admin_id::text FROM feature_test_ids),'role','authenticated')::text,true);
SELECT public.set_service_features((SELECT service_id FROM feature_test_ids),'{"points_store":false,"pos":false,"season_reset":false,"spiritual_notebook":false,"weekly_prep":false}'::jsonb);
DO $admin_can_set$ BEGIN IF private.is_feature_enabled((SELECT service_id FROM feature_test_ids),'points_store') THEN RAISE EXCEPTION 'super_admin_feature_write_failed'; END IF; END; $admin_can_set$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT leader_id::text FROM feature_test_ids),true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT leader_id::text FROM feature_test_ids),'role','authenticated')::text,true);
DO $leader_denied$ BEGIN
 BEGIN PERFORM public.set_service_features((SELECT service_id FROM feature_test_ids),'{"attendance":false}'::jsonb); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_leader_changed_features';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM public.submit_spiritual_notebook((SELECT membership_id FROM feature_test_ids),DATE '2026-12-18',ARRAY[]::uuid[],0,NULL,gen_random_uuid()); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_notebook_rpc_allowed';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
 BEGIN PERFORM public.review_weekly_preparation((SELECT lesson_id FROM feature_test_ids),gen_random_uuid(),'approved',NULL); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_weekly_prep_rpc_allowed';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END; $leader_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT super_admin_id::text FROM feature_test_ids),true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT super_admin_id::text FROM feature_test_ids),'role','authenticated')::text,true);
DO $dependencies$ BEGIN
 BEGIN PERFORM public.set_service_features((SELECT service_id FROM feature_test_ids),'{"points_store":true,"spiritual_notebook":false}'::jsonb); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_dependency_accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN PERFORM public.set_service_features((SELECT service_id FROM feature_test_ids),'{"points_store":false,"pos":true}'::jsonb); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_pos_dependency_accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN PERFORM public.set_service_features((SELECT service_id FROM feature_test_ids),'{"reports":true,"attendance":false}'::jsonb); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_reports_dependency_accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
END; $dependencies$;
DO $disabled_rpcs$
DECLARE v_service uuid := (SELECT service_id FROM feature_test_ids);
BEGIN
 BEGIN PERFORM * FROM public.get_points_seasons(v_service); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_points_store_rpc_allowed';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
 BEGIN PERFORM * FROM public.pos_lookup_student(v_service,gen_random_uuid()); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_pos_rpc_allowed';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END; $disabled_rpcs$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT super_admin_id::text FROM feature_test_ids),true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT super_admin_id::text FROM feature_test_ids),'role','authenticated')::text,true);
SELECT public.set_service_features((SELECT service_id FROM feature_test_ids),'{"points_store":true,"pos":false,"season_reset":true}'::jsonb);
DO $reenable$ BEGIN
 IF NOT private.is_feature_enabled((SELECT service_id FROM feature_test_ids),'points_store') OR private.is_feature_enabled((SELECT service_id FROM feature_test_ids),'pos') OR NOT private.is_feature_enabled((SELECT service_id FROM feature_test_ids),'season_reset') THEN RAISE EXCEPTION 'service_feature_reenable_failed'; END IF;
END; $reenable$;
DO $pos_disabled$ BEGIN
 BEGIN PERFORM * FROM public.pos_lookup_student((SELECT service_id FROM feature_test_ids),gen_random_uuid()); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_pos_feature_flag_ignored';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END; $pos_disabled$;
SELECT public.set_service_features((SELECT service_id FROM feature_test_ids),'{"pos":true,"season_reset":false}'::jsonb);
RESET ROLE;

SET LOCAL ROLE service_role;
DO $reset_disabled$
BEGIN
 BEGIN PERFORM * FROM public.reset_points_season_for_actor((SELECT service_id FROM feature_test_ids),(SELECT super_admin_id FROM feature_test_ids)); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_season_reset_rpc_allowed';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END; $reset_disabled$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT super_admin_id::text FROM feature_test_ids),true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT super_admin_id::text FROM feature_test_ids),'role','authenticated')::text,true);
SELECT public.set_service_features((SELECT service_id FROM feature_test_ids),'{"points_store":false,"pos":false,"season_reset":false}'::jsonb);
RESET ROLE;
SET LOCAL ROLE service_role;
DO $reset_points_store_disabled$ BEGIN
 BEGIN PERFORM * FROM public.reset_points_season_for_actor((SELECT service_id FROM feature_test_ids),(SELECT super_admin_id FROM feature_test_ids)); RAISE EXCEPTION 'TEST_ASSERTION_FAILED_reset_ignored_points_store_flag';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END; $reset_points_store_disabled$;
RESET ROLE;
ROLLBACK;
