-- Rollback for 20261221100000_linked_student_shared_sensitive_data.sql.
-- Removes only objects introduced by that migration.
DROP FUNCTION IF EXISTS public.merge_linked_student_sensitive_data(uuid, uuid, jsonb);
DROP POLICY IF EXISTS student_sensitive_data_shared_membership_select
  ON public.student_sensitive_data;
DROP POLICY IF EXISTS student_sensitive_data_merge_log_super_admin_select
  ON public.student_sensitive_data_merge_log;
DROP TABLE IF EXISTS public.student_sensitive_data_merge_log;
