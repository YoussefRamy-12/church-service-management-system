-- Points Store rollback for the objects created by the five Points Store migrations.
-- Review the complete file before execution. Run with a database owner on the intended
-- project. Take and verify a full backup first.
--
-- SAFETY:
-- * Section 0 is the emergency switch and is intentionally first.
-- * Sections 1 and 2 remove only feature-created RPC/private functions and triggers.
-- * Section 3 is OPTIONAL and destructive: it permanently drops all Points Store
--   tables, including the immutable points ledger. Export points_* first.
-- * No pre-existing table is dropped, truncated, updated, or deleted by this script.
--   The only changes to pre-existing tables are DROP TRIGGER statements for the
--   three triggers installed by the Points Store core migration.
-- * Do not use CASCADE. A dependency not listed here should stop the table removal.
-- * The core migration also REVOKED UPDATE, DELETE on the pre-existing
--   public.spiritual_notebook_submissions table from PUBLIC, anon, authenticated.
--   The repository does not record the ACL state before that migration, so this
--   script deliberately does NOT guess/re-grant those privileges. Restore the
--   captured pre-migration ACL manually if a full rollback requires it.
--
-- Feature-owned objects inventoried from:
--   20261215090000_points_store_core.sql
--   20261215100000_points_store_pos.sql
--   20261215110000_points_store_analytics.sql
--   20261215120000_points_store_cards.sql
--   20261215130000_points_store_season_reset.sql

-- ============================================================================
-- SECTION 0 — EMERGENCY DISABLE (RUN FIRST)
-- Stop automatic notebook ledger credit and automatic season creation.
-- Notebook submissions and service creation continue without Points Store hooks.
-- This does not delete notebook submissions, services, or ledger rows.
-- ============================================================================
BEGIN;

DROP TRIGGER IF EXISTS spiritual_notebook_submission_points_credit
  ON public.spiritual_notebook_submissions;
DROP TRIGGER IF EXISTS spiritual_notebook_submission_points_adjustment
  ON public.spiritual_notebook_submissions;
DROP TRIGGER IF EXISTS services_create_initial_points_season
  ON public.services;

COMMIT;

-- ============================================================================
-- SECTION 1 — PUBLIC RPC FUNCTIONS
-- Drop public entry points before their private helper functions.
-- Signatures below are copied from the migration definitions.
-- ============================================================================
BEGIN;

DROP FUNCTION IF EXISTS public.reset_points_season_for_actor(uuid, uuid);
DROP FUNCTION IF EXISTS public.get_points_cards_data(uuid, uuid, uuid[]);
DROP FUNCTION IF EXISTS public.get_points_analytics(uuid, text, uuid, boolean);
DROP FUNCTION IF EXISTS public.get_points_seasons(uuid);
DROP FUNCTION IF EXISTS public.get_my_pos_transactions(uuid, integer);
DROP FUNCTION IF EXISTS public.pos_undo_spend(uuid, uuid, uuid);
DROP FUNCTION IF EXISTS public.pos_spend_points(uuid, uuid, integer, uuid, text);
DROP FUNCTION IF EXISTS public.pos_lookup_student(uuid, uuid);
DROP FUNCTION IF EXISTS public.revoke_points_store_operator(uuid, uuid);
DROP FUNCTION IF EXISTS public.grant_points_store_operator(uuid, uuid);
DROP FUNCTION IF EXISTS public.reset_points_season(uuid);
DROP FUNCTION IF EXISTS public.get_points_transaction_history(uuid, uuid, integer, integer);
DROP FUNCTION IF EXISTS public.get_student_points_balance(uuid, uuid);
DROP FUNCTION IF EXISTS public.reconcile_spiritual_notebook_points(uuid);

COMMIT;

-- ============================================================================
-- SECTION 2 — REMAINING LEDGER TRIGGERS AND PRIVATE FUNCTIONS
-- The two ledger triggers are on the feature-created points_transactions table.
-- The three notebook/service triggers were already removed in Section 0.
-- Do not drop the private schema; it predates this feature.
-- ============================================================================
BEGIN;

DROP TRIGGER IF EXISTS points_transactions_immutable
  ON public.points_transactions;
DROP TRIGGER IF EXISTS points_transactions_no_truncate
  ON public.points_transactions;

DROP FUNCTION IF EXISTS private.is_points_reset_actor_for_service(uuid, uuid);
DROP FUNCTION IF EXISTS private.can_operate_points_store(uuid);
DROP FUNCTION IF EXISTS private.points_store_undo_window();
DROP FUNCTION IF EXISTS private.points_store_max_spend_amount();
DROP FUNCTION IF EXISTS private.adjust_points_for_notebook_mutation();
DROP FUNCTION IF EXISTS private.credit_spiritual_notebook_submission();
DROP FUNCTION IF EXISTS private.create_initial_points_season();
DROP FUNCTION IF EXISTS private.reject_points_transaction_mutation();

COMMIT;

-- ============================================================================
-- SECTION 3 — OPTIONAL FULL TABLE REMOVAL (DESTRUCTIVE; RUN ONLY AFTER EXPORT)
-- This removes the complete Points Store data set, including the ledger.
-- It is not required to disable the feature. DROP TABLE removes the tables'
-- own indexes, constraints, RLS policies, comments, and table grants automatically.
-- Order: reset attempts/audit -> ledger -> independent operator grants -> seasons.
-- No CASCADE is used; unexpected dependencies cause a safe failure.
-- ============================================================================
--
-- REQUIRED EXPORT BEFORE UNCOMMENTING/RUNNING THIS SECTION:
--
-- 1) Export schema + data for every public.points_* table to a protected location:
--
-- pg_dump "$SUPABASE_DB_URL" \
--   --format=custom --no-owner --no-privileges \
--   --table='public.points_*' \
--   --file="points-store-full-$(date -u +%Y%m%dT%H%M%SZ).dump"
--
-- 2) Optional human-readable ledger CSV (run in psql; choose a secure local path):
--
-- \copy (SELECT * FROM public.points_transactions ORDER BY created_at, id) TO 'points_transactions.csv' CSV HEADER
--
-- Verify the dump exists, is non-empty, and can be listed/restored in a controlled
-- environment before proceeding. The dump contains sensitive service activity data.
--
-- BEGIN;
-- DROP TABLE IF EXISTS public.points_reset_attempts;
-- DROP TABLE IF EXISTS public.points_season_resets;
-- DROP TABLE IF EXISTS public.points_transactions;
-- DROP TABLE IF EXISTS public.points_store_operators;
-- DROP TABLE IF EXISTS public.points_seasons;
-- COMMIT;
--
-- END OF OPTIONAL SECTION 3
