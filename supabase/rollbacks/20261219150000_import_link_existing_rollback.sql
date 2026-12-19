-- Rollback only the two new public RPCs introduced by the import/link migration.
-- The trigger helper replacement is intentionally not dropped because it restores
-- no prior body; restore the previous helper definition from migration
-- 20261122144842_block_unverified_cross_service_identity_link.sql if rolling back
-- cross-service link support. Do not run this rollback until imports are paused.

DROP FUNCTION IF EXISTS public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
);
DROP FUNCTION IF EXISTS public.find_student_candidates_v2(uuid,text,date,text);
