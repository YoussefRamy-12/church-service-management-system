# Shared Identity & Multi-Service Rollout Guide

## 1. Migration Order (Expand-Only)

1. `supabase/migrations/20261128120000_student_identity_matching_and_linking.sql`
   - Adds `private.normalize_ar_name`, `private.normalize_phone`, `students.normalized_name`, unique index `idx_students_normalized_name_birth_date`, `student_identity_review_requests`, `student_identity_link_events`, `find_student_candidates`, `register_service_student_v2`, `resolve_identity_review`, and updates `update_service_student`.
2. `supabase/migrations/20261128150000_shared_servant_persons.sql`
   - Adds `public.servant_persons`, `public.servant_person_backfill_conflicts`, `private.normalize_servant_name`, `private.normalize_servant_phone`, `private.is_user_super_admin`, dual-write triggers, `find_servant_candidates`, and `assign_servant_to_service`.

## 2. Rollback Steps (Per Migration)

- **Rollback `20261128150000_shared_servant_persons.sql`**:
  1. `DROP TRIGGER IF EXISTS servant_profile_person_fields_insert ON public.servant_profiles;`
  2. `DROP TRIGGER IF EXISTS servant_profile_person_fields_sync ON public.servant_profiles;`
  3. `DROP TRIGGER IF EXISTS servant_person_profile_fields_sync ON public.servant_persons;`
  4. `ALTER TABLE public.servant_profiles DROP CONSTRAINT IF EXISTS servant_profiles_person_fkey;`
  5. `DROP FUNCTION IF EXISTS public.assign_servant_to_service(uuid, uuid, text, uuid, uuid), public.find_servant_candidates(text, text), private.is_user_super_admin(uuid), private.sync_servant_profile_person_fields(), private.sync_servant_person_profile_fields(), private.normalize_servant_name(text), private.normalize_servant_phone(text);`
  6. `DROP TABLE IF EXISTS public.servant_person_backfill_conflicts, public.servant_persons;`
- **Rollback `20261128120000_student_identity_matching_and_linking.sql`**:
  1. `DROP FUNCTION IF EXISTS public.resolve_identity_review(uuid, text, uuid), public.register_service_student_v2(uuid, text, uuid, text, date, text, text, text, text, boolean, timestamptz, text, uuid, uuid, uuid, text), public.find_student_candidates(uuid, text, date, text);`
  2. `DROP INDEX IF EXISTS public.idx_students_normalized_name_birth_date;`
  3. `ALTER TABLE public.students DROP COLUMN IF EXISTS normalized_name;`
  4. `DROP TABLE IF EXISTS public.student_identity_link_events, public.student_identity_review_requests;`
  5. `DROP FUNCTION IF EXISTS private.normalize_ar_name(text), private.normalize_phone(text);`
  6. Re-apply `20261122141313_students_update_nullable_date_guard.sql` to restore prior `update_service_student`.

## 3. Pre-Deploy Checks

1. Run `supabase/audit/duplicate_students_report.sql` against production (**read-only**).
   - Resolve any `same_normalized_name_and_birth_date = true` pairs before applying `20261128120000` (the unique index `idx_students_normalized_name_birth_date` will abort the migration if duplicates exist).
2. Confirm `supabase/tests/20261128121000_student_identity_workflow.sql` and `supabase/tests/20261128151000_shared_servant_identity.sql` pass in staging.

## 4. Post-Deploy Verification Queries

### Prove no duplicate students exist on `(normalized_name, birth_date)`
```sql
SELECT normalized_name, birth_date, count(*) AS cnt
FROM public.students
WHERE birth_date IS NOT NULL
GROUP BY normalized_name, birth_date
HAVING count(*) > 1;
```
Expected: `0 rows`.

### Prove each service sees only its own roster
```sql
SELECT ss.service_id, count(*) AS active_or_pending_members
FROM public.service_students AS ss
WHERE ss.status IN ('active', 'pending')
GROUP BY ss.service_id;
```
And as an authenticated service user (`SET LOCAL ROLE authenticated`), `SELECT count(DISTINCT service_id) FROM public.get_service_student_directory(<service_id>);` returns only that service's roster.
