-- Restore the exact trigger function body from
-- 20261122144842_block_unverified_cross_service_identity_link.sql.
CREATE OR REPLACE FUNCTION private.enforce_verified_student_membership_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_identity_service_id uuid;
BEGIN
  SELECT s.service_id INTO v_identity_service_id
  FROM public.students s
  WHERE s.id = NEW.student_id;

  IF v_identity_service_id IS NULL THEN
    RAISE EXCEPTION 'global_student_identity_not_found'
      USING ERRCODE = '23503';
  END IF;

  IF v_identity_service_id <> NEW.service_id
     AND NOT (SELECT private.is_super_admin()) THEN
    RAISE EXCEPTION 'cross_service_identity_link_requires_verified_workflow'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.enforce_verified_student_membership_link() FROM PUBLIC, anon, authenticated;

-- Remove the two public RPCs introduced in Phase 1. Their removal is required
-- to prevent a stale v3 definition from depending on the Phase 1.1 trigger signal.
DROP FUNCTION IF EXISTS public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
);
DROP FUNCTION IF EXISTS public.find_student_candidates_v2(uuid,text,date,text);
