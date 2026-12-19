-- Rollback only the two new public RPCs introduced by the import/link migration.
-- No existing function, table, policy, trigger, or column is dropped or reverted.

DROP FUNCTION IF EXISTS public.register_service_student_v3(
  uuid,text,uuid,text,date,text,text,text,text,boolean,timestamptz,text,uuid,uuid,uuid,text,uuid
);
DROP FUNCTION IF EXISTS public.find_student_candidates_v2(uuid,text,date,text);
