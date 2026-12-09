-- Service branding RLS, constraints, and Storage policy regression tests.
-- Run only against a disposable local Supabase database after applying the
-- service_branding migration. This script rolls back all fixtures.
BEGIN;

CREATE TEMP TABLE branding_test_ids AS
SELECT
  gen_random_uuid() AS service_a,
  gen_random_uuid() AS service_b,
  gen_random_uuid() AS leader_id,
  gen_random_uuid() AS helper_id,
  gen_random_uuid() AS class_servant_id,
  gen_random_uuid() AS other_service_admin_id,
  gen_random_uuid() AS system_admin_id,
  gen_random_uuid() AS stage_id,
  gen_random_uuid() AS class_id;

INSERT INTO public.services (id, name, church_name, meeting_start_time)
SELECT service_a, 'Branding Test A', 'Test Church', '15:00'::time
FROM branding_test_ids
UNION ALL
SELECT service_b, 'Branding Test B', 'Test Church', '16:00'::time
FROM branding_test_ids;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
SELECT id, 'authenticated', 'authenticated',
       id::text || '@branding.invalid', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()
FROM (
  SELECT leader_id AS id FROM branding_test_ids
  UNION ALL SELECT helper_id FROM branding_test_ids
  UNION ALL SELECT class_servant_id FROM branding_test_ids
  UNION ALL SELECT other_service_admin_id FROM branding_test_ids
  UNION ALL SELECT system_admin_id FROM branding_test_ids
) actors;

INSERT INTO public.stages (id, service_id, name)
SELECT stage_id, service_a, 'Branding Test Stage' FROM branding_test_ids;

INSERT INTO public.classes (id, stage_id, service_id, name)
SELECT class_id, stage_id, service_a, 'Branding Test Class' FROM branding_test_ids;

INSERT INTO public.servant_profiles (
  auth_user_id, service_id, name, phone, birth_date, work_study,
  role, account_status, stage_id, class_id
)
SELECT leader_id, service_a, 'Leader', '01000000001', '1980-01-01',
       'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM branding_test_ids
UNION ALL
SELECT helper_id, service_a, 'Helper', '01000000002', '1980-01-02',
       'عمل', 'overall_helper'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM branding_test_ids
UNION ALL
SELECT class_servant_id, service_a, 'Class Servant', '01000000003', '1980-01-03',
       'عمل', 'class_servant'::public.servant_role,
       'active'::public.servant_account_status, stage_id, class_id
FROM branding_test_ids
UNION ALL
SELECT other_service_admin_id, service_b, 'Other Service Leader', '01000000004',
       '1980-01-04', 'عمل', 'overall_leader'::public.servant_role,
       'active'::public.servant_account_status, NULL, NULL
FROM branding_test_ids;

INSERT INTO public.system_administrators (auth_user_id, status)
SELECT system_admin_id, 'active' FROM branding_test_ids;

-- Overall leader can update their own service branding.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT leader_id::text FROM branding_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT leader_id::text FROM branding_test_ids),
                     'role', 'authenticated')::text, true);
UPDATE public.services
SET description = 'updated by leader', primary_color = '#112233', logo_version = 1765300000000000
WHERE id = (SELECT service_a FROM branding_test_ids);
RESET ROLE;

DO $leader_assert$
BEGIN
  IF (SELECT description FROM public.services WHERE id = (SELECT service_a FROM branding_test_ids))
       IS DISTINCT FROM 'updated by leader' THEN
    RAISE EXCEPTION 'overall_leader could not update branding for own service';
  END IF;
END;
$leader_assert$;

-- Overall helper can update their own service branding.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT helper_id::text FROM branding_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT helper_id::text FROM branding_test_ids),
                     'role', 'authenticated')::text, true);
UPDATE public.services
SET description = 'updated by helper', secondary_color = '#445566'
WHERE id = (SELECT service_a FROM branding_test_ids);
RESET ROLE;

DO $helper_assert$
BEGIN
  IF (SELECT description FROM public.services WHERE id = (SELECT service_a FROM branding_test_ids))
       IS DISTINCT FROM 'updated by helper' THEN
    RAISE EXCEPTION 'overall_helper could not update branding for own service';
  END IF;
END;
$helper_assert$;

-- A class servant cannot update branding.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT class_servant_id::text FROM branding_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT class_servant_id::text FROM branding_test_ids),
                     'role', 'authenticated')::text, true);
DO $class_servant_block$
DECLARE v_rows integer;
BEGIN
  UPDATE public.services SET description = 'must not be written'
  WHERE id = (SELECT service_a FROM branding_test_ids);
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'class_servant unexpectedly updated service branding';
  END IF;
END;
$class_servant_block$;
RESET ROLE;

-- An overall leader assigned to another service cannot update this service.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT other_service_admin_id::text FROM branding_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT other_service_admin_id::text FROM branding_test_ids),
                     'role', 'authenticated')::text, true);
DO $cross_service_block$
DECLARE v_rows integer;
BEGIN
  UPDATE public.services SET description = 'cross-service write'
  WHERE id = (SELECT service_a FROM branding_test_ids);
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'servant of another service updated this service branding';
  END IF;
END;
$cross_service_block$;
RESET ROLE;

-- Active system administrator can update any service.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', (SELECT system_admin_id::text FROM branding_test_ids), true);
SELECT set_config('request.jwt.claims',
  jsonb_build_object('sub', (SELECT system_admin_id::text FROM branding_test_ids),
                     'role', 'authenticated')::text, true);
UPDATE public.services
SET description = 'updated by system admin', accent_color = '#778899'
WHERE id = (SELECT service_a FROM branding_test_ids);
RESET ROLE;

DO $system_admin_assert$
BEGIN
  IF (SELECT description FROM public.services WHERE id = (SELECT service_a FROM branding_test_ids))
       IS DISTINCT FROM 'updated by system admin' THEN
    RAISE EXCEPTION 'active system administrator could not update branding';
  END IF;
END;
$system_admin_assert$;

-- The existing services UPDATE policy is row-scoped and applies to
-- the new columns; authenticated has table-level UPDATE, not a column allowlist.
DO $service_update_policy$
DECLARE
  v_qual text;
  v_check text;
BEGIN
  SELECT qual, with_check INTO v_qual, v_check
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'public' AND tablename = 'services'
    AND policyname = 'services_admin_update_service_scope';
  IF v_qual NOT LIKE '%is_overall_admin_for_service%'
     OR v_check NOT LIKE '%is_overall_admin_for_service%' THEN
    RAISE EXCEPTION 'services update policy no longer scopes access through is_overall_admin_for_service';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.services', 'name_en', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'description', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'logo_path', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'logo_version', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'primary_color', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'secondary_color', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'accent_color', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.services', 'palette_source', 'UPDATE') THEN
    RAISE EXCEPTION 'authenticated table grants do not cover the branding columns';
  END IF;
END;
$service_update_policy$;

-- Constraints reject malformed HEX values and palette sources.
DO $invalid_hex$
BEGIN
  BEGIN
    UPDATE public.services SET primary_color = '#12GG00'
    WHERE id = (SELECT service_a FROM branding_test_ids);
    RAISE EXCEPTION 'invalid HEX color was accepted';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
END;
$invalid_hex$;

DO $invalid_palette_source$
BEGIN
  BEGIN
    UPDATE public.services SET palette_source = 'random'
    WHERE id = (SELECT service_a FROM branding_test_ids);
    RAISE EXCEPTION 'invalid palette_source was accepted';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
END;
$invalid_palette_source$;

-- Verify the private bucket configuration and all four bucket-scoped policies.
DO $storage_policy_assert$
DECLARE
  v_public boolean;
  v_limit bigint;
  v_mimes text[];
  v_policy_count integer;
  v_select_qual text;
  v_insert_check text;
  v_update_qual text;
  v_delete_qual text;
BEGIN
  SELECT public, file_size_limit, allowed_mime_types
  INTO v_public, v_limit, v_mimes
  FROM storage.buckets WHERE id = 'service-logos';

  IF NOT FOUND OR v_public OR v_limit <> 2097152
     OR v_mimes IS DISTINCT FROM ARRAY['image/png', 'image/jpeg', 'image/webp']::text[] THEN
    RAISE EXCEPTION 'service-logos bucket settings are incorrect';
  END IF;

  SELECT count(*) INTO v_policy_count
  FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname IN (
      'service_logos_select_members',
      'service_logos_insert_admins',
      'service_logos_update_admins',
      'service_logos_delete_admins'
    );
  IF v_policy_count <> 4 THEN
    RAISE EXCEPTION 'expected four service-logos object policies, found %', v_policy_count;
  END IF;

  SELECT qual INTO v_select_qual FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname = 'service_logos_select_members';
  SELECT with_check INTO v_insert_check FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname = 'service_logos_insert_admins';
  SELECT qual INTO v_update_qual FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname = 'service_logos_update_admins';
  SELECT qual INTO v_delete_qual FROM pg_catalog.pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname = 'service_logos_delete_admins';

  IF NOT ('00000000-0000-0000-0000-000000000001/logo.jpg' ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)
     OR v_insert_check NOT LIKE '%is_overall_admin_for_service%'
     OR v_update_qual NOT LIKE '%is_overall_admin_for_service%'
     OR v_delete_qual NOT LIKE '%is_overall_admin_for_service%' THEN
    RAISE EXCEPTION 'service-logos policies do not use the required membership/admin helpers';
  END IF;
END;
$storage_policy_assert$;

ROLLBACK;
)
     OR ('00000000-0000-0000-0000-000000000001/logo.jpeg' ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)
     OR v_insert_check NOT LIKE '%is_overall_admin_for_service%'
     OR v_update_qual NOT LIKE '%is_overall_admin_for_service%'
     OR v_delete_qual NOT LIKE '%is_overall_admin_for_service%' THEN
    RAISE EXCEPTION 'service-logos policies do not use the required membership/admin helpers';
  END IF;
END;
$storage_policy_assert$;

ROLLBACK;
)
     OR v_select_qual NOT LIKE '%can_access_service%' OR v_select_qual NOT LIKE '%split_part%' OR v_select_qual NOT LIKE '%logo%'
     OR v_insert_check NOT LIKE '%is_overall_admin_for_service%'
     OR v_update_qual NOT LIKE '%is_overall_admin_for_service%'
     OR v_delete_qual NOT LIKE '%is_overall_admin_for_service%' THEN
    RAISE EXCEPTION 'service-logos policies do not use the required membership/admin helpers';
  END IF;
END;
$storage_policy_assert$;

ROLLBACK;
