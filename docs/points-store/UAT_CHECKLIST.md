# Points Store — UAT & Release Checklist
# قائمة اختبار القبول والتشغيل

> **Scope / النطاق:** This checklist is derived from the five Points Store migrations and their five SQL regression scripts in `supabase/`, plus the checked-in Edge Function and Firebase Hosting configuration. It is a runbook, not evidence that production has already been changed.
>
> **Known baseline tests:** The **5 pre-existing failing tests** and the **2 system admin logo tests** are unrelated to this feature and are not Points Store acceptance failures. Track them separately; do not attribute them to this release.

## A. Before / قبل البدء

### A1. Backup and change window

- [ ] Confirm the target is the intended **UAT** Supabase project, not production.
- [ ] Take a full Supabase backup (database schema and data; include Auth/Storage exports where required by the project's backup policy). Confirm the backup completed and is recoverable before continuing.
- [ ] Record backup identifier and exact timestamp in UTC and Cairo time:
  - Backup ID / reference: ____________________
  - UTC: ____________________
  - Africa/Cairo: ____________________
  - Operator: ____________________
- [ ] Agree quiet hours with service leaders. During the migration window, stop Spiritual Notebook submissions, service creation, POS sales/refunds, and season-reset actions. Keep users out of the web app while schema and web versions are changing.
- [ ] Record the current deployed web URL, Supabase project ref, current migration version, and current Edge Function deployment/version.
- [ ] Capture the existing ACLs on `public.spiritual_notebook_submissions`. The core migration explicitly revokes UPDATE and DELETE from PUBLIC, anon, and authenticated; the repository does not contain the pre-migration ACL snapshot needed to restore it automatically.
- [ ] Confirm the app's production/UAT browser origin. The Edge Function's code default is exactly `https://church-services-management.web.app`. Add any other exact UAT origin explicitly; do not use a wildcard.

### A2. Migration list — apply in filename order

Apply only these five files, one at a time, in this exact order:

| Order | Migration file | Purpose |
|---:|---|---|
| 1 | `20261215090000_points_store_core.sql` | Creates service-scoped seasons and immutable points ledger; seeds an initial season for each existing service; installs service-created season and Spiritual Notebook credit/adjustment triggers; reconciles historical notebook submissions; adds balance, history, reconciliation, and legacy reset RPCs. |
| 2 | `20261215100000_points_store_pos.sql` | Creates POS operator permissions; adds operator grant/revoke and POS lookup, spend, undo, and cashier-history RPCs; defines the 1,000-point maximum spend and 10-minute cashier undo window. |
| 3 | `20261215110000_points_store_analytics.sql` | Adds leadership-only season listing and earned/spent/balance analytics RPCs. |
| 4 | `20261215120000_points_store_cards.sql` | Adds the service/class/student-scoped printable-card data RPC, with a maximum of 300 visible students per call. |
| 5 | `20261215130000_points_store_season_reset.sql` | Creates reset audit and failed-attempt throttle tables; adds actor-ID authorization and the service-role-only season-reset RPC. |

The matching database regression scripts are:

1. `supabase/tests/20261215091000_points_store_core.sql`
2. `supabase/tests/20261215101000_points_store_pos.sql`
3. `supabase/tests/20261215111000_points_store_analytics.sql`
4. `supabase/tests/20261215121000_points_store_cards.sql`
5. `supabase/tests/20261215131000_points_store_season_reset.sql`

**Important:** Each SQL test file says it is for a disposable local Supabase database and wraps fixtures in a transaction ending with `ROLLBACK`. Run these regression scripts on a disposable local/test database after applying their prerequisite migrations; do not use them as production migration files or assume they are a substitute for live UAT.

### A3. Common gate after EACH migration

- [ ] Apply exactly one migration.
- [ ] Confirm the migration completed without SQL errors and the expected object(s) exist (see the per-migration gates below).
- [ ] Confirm the Spiritual Notebook screen still opens and can read existing submissions.
- [ ] After migration 1, submit one controlled UAT notebook entry using a dedicated test student and a fresh eligible period. Capture its submission UUID. Confirm exactly one matching `earn` row exists in `public.points_transactions`, with the same points total and service/membership.
- [ ] After migrations 2–5, confirm that same notebook submission and its single ledger earn row still exist. If a fresh notebook submission is used as an additional smoke test, use a new valid period/submission UUID and verify exactly one earn row for it.
- [ ] Run the reconciliation query below after each migration. For untouched submissions, each service's `notebook_total` must equal `ledger_earned_total`, and `difference` must be zero.

**One-submission / one-earn verification** (replace the UUID with the controlled UAT submission ID):

```sql
SELECT
  count(*) AS earn_rows,
  COALESCE(sum(points), 0)::bigint AS ledger_points,
  count(DISTINCT service_id) AS services,
  count(DISTINCT service_student_id) AS memberships,
  count(DISTINCT season_id) AS seasons
FROM public.points_transactions
WHERE transaction_type = 'earn'
  AND source_type = 'spiritual_notebook_submission'
  AND source_id = '<submission-uuid>'::uuid;
```

Expected: `earn_rows = 1`; `ledger_points` equals that submission's `total_points`; each distinct-count is 1.

**Reconciliation query** (the same invariant documented in the core migration and exercised by the core SQL test):

```sql
SELECT
  s.id AS service_id,
  COALESCE(n.notebook_total, 0) AS notebook_total,
  COALESCE(l.ledger_earned_total, 0) AS ledger_earned_total,
  COALESCE(n.notebook_total, 0) - COALESCE(l.ledger_earned_total, 0) AS difference
FROM public.services s
LEFT JOIN (
  SELECT service_id, sum(total_points)::bigint AS notebook_total
  FROM public.spiritual_notebook_submissions
  GROUP BY service_id
) n ON n.service_id = s.id
LEFT JOIN (
  SELECT service_id, sum(points)::bigint AS ledger_earned_total
  FROM public.points_transactions
  WHERE transaction_type = 'earn'
    AND source_type = 'spiritual_notebook_submission'
  GROUP BY service_id
) l ON l.service_id = s.id
ORDER BY s.id;
```

Expected for each service: `difference = 0`.

**Interpretation caveat:** This raw earn-vs-submission reconciliation is the initial-credit invariant. The core migration also installs an adjustment trigger for privileged edits/deletes of notebook submissions; those corrections are appended as `adjustment` rows and the original earn row remains immutable. After such edits/deletes, compare the earn plus related adjustment ledger effects for the affected submission rather than expecting the raw earn-only query above to remain equal to the changed notebook total.

### A4. Per-migration object gate

| After applying | Verify these feature objects exist |
|---|---|
| Core | Tables `public.points_seasons`, `public.points_transactions`; five explicit core indexes; four core RLS policies; five triggers; eight functions (four in `private`, four public RPCs). |
| POS | Table `public.points_store_operators`; two explicit indexes; two RLS policies; nine new functions (three in `private`, six public RPCs). |
| Analytics | Public functions `get_points_seasons(uuid)` and `get_points_analytics(uuid,text,uuid,boolean)`. |
| Cards | Public function `get_points_cards_data(uuid,uuid,uuid[])`. |
| Season reset | Tables `public.points_season_resets`, `public.points_reset_attempts`; two explicit indexes; one RLS policy; private actor helper and public actor-reset RPC. |

A quick object probe after all five migrations:

```sql
SELECT to_regclass('public.points_seasons') AS points_seasons,
       to_regclass('public.points_transactions') AS points_transactions,
       to_regclass('public.points_store_operators') AS points_store_operators,
       to_regclass('public.points_season_resets') AS points_season_resets,
       to_regclass('public.points_reset_attempts') AS points_reset_attempts;

SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE (n.nspname = 'public' AND p.proname LIKE '%points%')
   OR (n.nspname = 'private' AND p.proname LIKE '%points%')
ORDER BY n.nspname, p.proname, arguments;
```

## B. Deploy the season-reset Edge Function / نشر Edge Function

### B1. Required secrets and CORS

The checked-in function reads exactly these environment variables:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `RESET_POINTS_ALLOWED_ORIGINS`

Set them in the target Supabase project. Keep the service-role key secret; it must never be included in Flutter build defines or browser code.

```sh
supabase secrets set --project-ref "$PROJECT_REF" \
  SUPABASE_URL="https://$PROJECT_REF.supabase.co" \
  SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  SUPABASE_SERVICE_ROLE_KEY="$SUPABASE_SERVICE_ROLE_KEY" \
  RESET_POINTS_ALLOWED_ORIGINS="https://church-services-management.web.app"
```

The code's default allowed origin is `https://church-services-management.web.app`. Set `RESET_POINTS_ALLOWED_ORIGINS` to a comma-separated list of exact approved origins (scheme + host, no trailing slash) when UAT uses another host. Do not use `*`. Verify the origin actually serving the UAT web app before deploying.

### B2. Deploy command

```sh
supabase functions deploy reset-points-season --project-ref "$PROJECT_REF"
```

The function has JWT verification enabled by Supabase's default; do not disable it.

### B3. Curl negative tests

Use a disposable UAT service, a real signed-in authorized leader/helper JWT, and UAT credentials only. The request body field names are exactly `service_id`, `password`, and `confirmation`.

**Wrong password** — expected HTTP 401 and `PASSWORD_VERIFICATION_FAILED`:

```sh
curl -i --request POST \
  --url "https://$PROJECT_REF.supabase.co/functions/v1/reset-points-season" \
  --header "Authorization: Bearer $USER_JWT" \
  --header "apikey: $SUPABASE_ANON_KEY" \
  --header "Content-Type: application/json" \
  --data "{\"service_id\":\"$SERVICE_ID\",\"password\":\"intentionally-wrong-password\",\"confirmation\":\"$SERVICE_NAME\"}"
```

**Wrong confirmation name, with the correct password** — expected HTTP 400 and `SERVICE_NAME_MISMATCH`:

```sh
curl -i --request POST \
  --url "https://$PROJECT_REF.supabase.co/functions/v1/reset-points-season" \
  --header "Authorization: Bearer $USER_JWT" \
  --header "apikey: $SUPABASE_ANON_KEY" \
  --header "Content-Type: application/json" \
  --data "{\"service_id\":\"$SERVICE_ID\",\"password\":\"$CURRENT_USER_PASSWORD\",\"confirmation\":\"definitely-not-the-service-name\"}"
```

- [ ] Confirm the wrong-password attempt is recorded as `succeeded = false`.
- [ ] Confirm the wrong-confirmation attempt is recorded as `succeeded = true` for password verification, even though the reset is rejected at the confirmation step.
- [ ] Optional throttle check on UAT only: after five failed password attempts within 15 minutes, the next attempt returns HTTP 429 `TOO_MANY_ATTEMPTS`. Do not perform repeated password failures against production.

## C. Deploy web / نشر تطبيق الويب

The repository's `firebase.json` publishes `build/web`, and `.firebaserc` identifies the Firebase project as `church-services-management`.

1. [ ] Confirm the target Supabase URL and publishable/anon key for the intended environment.
2. [ ] Build the web app with public client configuration only:

```sh
flutter pub get
flutter build web --release \
  --dart-define=SUPABASE_URL="https://$PROJECT_REF.supabase.co" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"
```

3. [ ] Deploy the built `build/web` directory to the configured Firebase Hosting project:

```sh
firebase deploy --only hosting --project church-services-management
```

4. [ ] Verify the deployed origin matches one of the Edge Function CORS allow-list entries.
5. [ ] Verify Supabase Auth Site URL and Redirect URLs include the deployed web origin and the app's `/auth/callback` and `/reset-password` routes.
6. [ ] Sign in and confirm the browser is running the new build. Do not expose the service-role key in build arguments.

## D. UAT scenarios / سيناريوهات اختبار القبول

Run these with dedicated UAT users, students, services, and disposable balances. Record screenshots/transaction IDs for each scenario.

### D1. Grant POS permission

1. Sign in as an active overall leader/helper for Service A.
2. Open Points Store operator management.
3. Select an active servant account in Service A and grant POS operator permission.
4. Sign in as that servant and open the POS page.
5. [ ] Expected: permission is created once; the active operator can look up an active student in Service A and see the POS-supported fields/balance.

### D2. Revoke POS permission

1. As the service overall leader/helper, revoke the same operator's permission.
2. Refresh/reopen the operator's POS page and attempt a student lookup.
3. [ ] Expected: access is denied immediately; the revoked operator row remains as audit history with `revoked_at` and `revoked_by` populated.

### D3. POS spend

1. Grant a test cashier active POS permission.
2. Prepare an active Service A student with exactly 100 points in the open season.
3. Scan/search the student, enter 80 points, and confirm the sale.
4. [ ] Expected: one `spend` transaction for 80 points; returned balance is 20.

### D4. Insufficient balance

1. Using the same student with 20 points remaining, attempt to spend 21 points with a new operation.
2. [ ] Expected: the operation fails with insufficient balance; no spend row is added and balance remains 20.

### D5. Double scan / retry idempotency

1. Start a POS spend and capture its operation ID before sending.
2. Simulate a timeout/double scan/retry by submitting the exact same student, amount, cashier, and operation ID again.
3. [ ] Expected: the original transaction/result is returned; exactly one spend row exists for that service + operation ID. Reusing the same ID with a different amount/student/cashier is rejected as an operation-ID conflict.

### D6. Undo within the window

1. Have the original cashier make a spend in the current open season.
2. Within 10 minutes, have that same cashier undo it using a new undo operation ID.
3. [ ] Expected: one linked `refund` row restores the points; repeating the same undo operation ID returns the original refund. A second distinct undo operation is blocked.
4. Note: an overall service admin may undo another cashier's spend even after the 10-minute window, provided the spend's season is still open.

### D7. Undo after the window

1. Create a spend as a non-admin cashier.
2. Wait more than 10 minutes (or use a controlled UAT fixture with an old `created_at`).
3. Attempt undo as the original cashier.
4. [ ] Expected: blocked with `pos_undo_window_expired`; no refund row is inserted.

### D8. Undo after season reset

1. Create a spend in the current season.
2. Reset the season using the authorized reset flow.
3. Attempt to undo the old spend as both the original cashier and a service overall admin.
4. [ ] Expected: both are blocked with `spend_season_is_closed`; no refund is inserted into the new season.

### D9. Class servant access boundaries

1. Sign in as a class servant who has **not** been granted POS operator permission.
2. Attempt to open POS and analytics.
3. [ ] Expected: POS is denied because the servant has no explicit POS operator grant; analytics is denied because class-scoped servant access is not leadership analytics access.
4. If a class servant is explicitly granted POS operator permission, verify POS is then allowed but analytics remains denied. The SQL tests deliberately model a class servant who is also a POS operator and confirm that POS capability does not grant analytics access.

### D10. Analytics hand calculation

Use a test service with three active memberships and these ledger entries (the same arithmetic exercised in the analytics regression test):

| Student | Earn | Adjustment | Spend | Refund | Earned metric | Spent metric | Current balance |
|---|---:|---:|---:|---:|---:|---:|---:|
| A | 100 | -10 | 20 | 5 | 90 | 15 | 75 |
| B | 40 | 0 | 10 | 0 | 40 | 10 | 30 |
| C | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **Total** | **140** | **-10** | **30** | **5** | **130** | **25** | **105** |

1. Sign in as the overall leader/helper for that service.
2. Open analytics for the current season and select Earned, Spent, and Balance separately.
3. [ ] Expected totals: Earned = 130; Spent = 25; Balance = 105. Active zero-point Student C is included in the population.
4. [ ] Confirm class servants and POS operators cannot open/read analytics, and an overall admin for another service cannot read this service's analytics.

### D11. Export, print, and scan a points card

1. As a user allowed to export the target class, export one student's points card.
2. Export the class sheet for that class.
3. Print one exported card on paper.
4. Scan that printed card at the POS.
5. [ ] Expected: the card displays the correct student, class, current-season balance, earned total, and Cairo as-of date; the printed QR/code resolves to the same student in the correct service at POS. The SQL RPC limits each call to 300 visible active students.

### D12. Season reset — wrong password, wrong name, correct details

1. Sign in as an active overall leader/helper or super administrator with reset permission.
2. Open season reset for the disposable UAT service.
3. Submit the correct service name with an incorrect current password.
4. [ ] Expected: HTTP 401 / `PASSWORD_VERIFICATION_FAILED`; no season is closed and no new season is created.
5. Submit the correct password but a confirmation string that does not exactly match the service name.
6. [ ] Expected: HTTP 400 / `SERVICE_NAME_MISMATCH`; no reset occurs.
7. Submit the correct current password and exact service name.
8. [ ] Expected: success response includes `new_season_id`, `students_with_balance`, and `points_cleared`; previous season is closed; exactly one new season is open; `points_season_resets` has the audit row; all old ledger rows remain unchanged. Reset clears the current-season view; it does not delete the ledger.

### D13. Notebook submission after reset

1. Complete a successful season reset for the UAT service.
2. Submit a new Spiritual Notebook entry for an active student in a fresh eligible period.
3. [ ] Expected: exactly one new `earn` row is created against the newly opened season; the student's current-season balance increases by the submitted total. The previous season's transactions remain in history.

### D14. Same student, two services, separate wallets

1. Use one global student identity with active memberships in Service A and Service B.
2. Seed/earn distinct balances in each service (the card regression fixture uses Service A: 100 earn + 5 adjustment - 20 spend + 5 refund = 90 balance; Service B: 40 earn - 10 spend = 30 balance).
3. Query/export/scan the student separately in each service.
4. [ ] Expected: Service A shows 90 and Service B shows 30. No balance, transaction, or authorization leaks across services.

### D15. Two phones racing to spend 80 and 70 from 100

1. Prepare one active student with exactly 100 points in the current Service A season.
2. Grant POS access to two active servants and sign in on two separate phones.
3. Coordinate both phones to submit spends at nearly the same time: Phone A requests 80 points with a unique operation ID; Phone B requests 70 points with a different unique operation ID.
4. [ ] Expected: exactly one spend succeeds. The other waits for the membership-row lock and then fails with insufficient balance. If Phone A succeeds, final balance is 20; if Phone B succeeds, final balance is 30. Exactly one spend row exists.
5. [ ] Record both operation IDs, both responses, final balance, and transaction count.

The POS SQL test contains an explicit manual two-session equivalent: session A starts a transaction and spends 80 while holding the transaction open; session B attempts 70 and must wait; after A commits, B must fail with `insufficient_points`. Repeat the equivalent using two phones for the UI-level acceptance check.

## E. Rollback decision points / قرارات التراجع

| Situation | Action |
|---|---|
| Notebook credit or service-created season behavior must be stopped immediately, while leaving all data intact | Run **Section 0** of `docs/points-store/ROLLBACK.sql` first. Notebook submissions and service creation continue; they no longer invoke the Points Store triggers. |
| Public RPCs must be disabled but the data retained for investigation | Run Section 0 if not already run, then **Section 1**, then **Section 2**. Do not run Section 3. |
| Complete feature removal is approved | Stop/rollback the web app first so it no longer calls these RPCs; disable/delete the deployed `reset-points-season` Edge Function; run Sections 0, 1, and 2 in that order; take and verify the required `points_*` export; only then run optional Section 3. |
| Unexpected dependencies prevent a table drop | Stop. Do not add `CASCADE`. Inspect the dependency and obtain DBA approval before changing the script. |

Additional rollback notes:

- Section 0 drops only the three feature-owned triggers on the pre-existing `spiritual_notebook_submissions` and `services` tables.
- Section 1 removes the public RPC functions. Section 2 removes the two remaining triggers on `public.points_transactions` and the eight private helper/trigger functions. The `private` schema itself is pre-existing and is not dropped.
- Section 3 drops only these five feature-created tables: `points_reset_attempts`, `points_season_resets`, `points_transactions`, `points_store_operators`, and `points_seasons`. Their indexes, RLS policies, comments, and table grants disappear with them.
- The core migration's revocation of UPDATE/DELETE on the pre-existing notebook submissions table is not reversed automatically because the repository does not show the original ACL. Restore from the captured pre-migration ACL snapshot, not from guessed grants.
- The SQL rollback does not remove the deployed web build or Edge Function by itself. Perform those hosting/function actions separately.

## F. Sign-off / الاعتماد النهائي

| Role | Name | Result (Pass / Fail / N/A) | Evidence / ticket | Date & time |
|---|---|---|---|---|
| UAT coordinator |  |  |  |  |
| Spiritual Notebook owner |  |  |  |  |
| Service overall leader/helper |  |  |  |  |
| POS operator representative |  |  |  |  |
| Analytics/card export reviewer |  |  |  |  |
| Supabase/database owner |  |  |  |  |
| Web/hosting owner |  |  |  |  |
| Release approver |  |  |  |  |

---

## Appendix 1 — Complete object inventory / جرد الكائنات المنشأة

The names below are taken from the five migration files. Constraint-backed indexes are included separately from explicitly named indexes.

### Tables (5)

- `public.points_seasons`
- `public.points_transactions`
- `public.points_store_operators`
- `public.points_season_resets`
- `public.points_reset_attempts`

All five tables have RLS enabled.

### Indexes

**Explicitly created indexes (9):**

- Core: `points_seasons_one_open_per_service_uidx`, `points_seasons_service_started_idx`, `points_transactions_wallet_history_idx`, `points_transactions_season_wallet_idx`, `points_transactions_source_lookup_idx`.
- POS: `points_store_operators_one_active_uidx`, `points_store_operators_user_service_idx`.
- Season reset: `points_season_resets_service_performed_idx`, `points_reset_attempts_throttle_idx`.

**Constraint-backed indexes (10):**

- `points_seasons_pkey`, `points_seasons_id_service_unique`.
- `points_transactions_pkey`, `points_transactions_operation_unique`, `points_transactions_source_unique`.
- `points_store_operators_pkey`.
- `points_season_resets_pkey`, `points_season_resets_closed_unique`, `points_season_resets_new_unique`.
- `points_reset_attempts_pkey`.

### Triggers (5)

- `points_transactions_immutable` — BEFORE UPDATE OR DELETE on `public.points_transactions`.
- `points_transactions_no_truncate` — BEFORE TRUNCATE on `public.points_transactions`.
- `services_create_initial_points_season` — AFTER INSERT on pre-existing `public.services`.
- `spiritual_notebook_submission_points_credit` — AFTER INSERT on pre-existing `public.spiritual_notebook_submissions`.
- `spiritual_notebook_submission_points_adjustment` — AFTER UPDATE OR DELETE on pre-existing `public.spiritual_notebook_submissions`.

### Functions (22)

**Private helpers / trigger functions (8):**

- `private.reject_points_transaction_mutation()`
- `private.create_initial_points_season()`
- `private.credit_spiritual_notebook_submission()`
- `private.adjust_points_for_notebook_mutation()`
- `private.points_store_max_spend_amount()`
- `private.points_store_undo_window()`
- `private.can_operate_points_store(uuid)`
- `private.is_points_reset_actor_for_service(uuid, uuid)`

**Public RPCs (14):**

- `public.reconcile_spiritual_notebook_points(uuid)`
- `public.get_student_points_balance(uuid, uuid)`
- `public.get_points_transaction_history(uuid, uuid, integer, integer)`
- `public.reset_points_season(uuid)`
- `public.grant_points_store_operator(uuid, uuid)`
- `public.revoke_points_store_operator(uuid, uuid)`
- `public.pos_lookup_student(uuid, uuid)`
- `public.pos_spend_points(uuid, uuid, integer, uuid, text)`
- `public.pos_undo_spend(uuid, uuid, uuid)`
- `public.get_my_pos_transactions(uuid, integer)`
- `public.get_points_seasons(uuid)`
- `public.get_points_analytics(uuid, text, uuid, boolean)`
- `public.get_points_cards_data(uuid, uuid, uuid[])`
- `public.reset_points_season_for_actor(uuid, uuid)`

### RLS policies (7)

- `points_seasons_read`
- `points_seasons_read_scope_guard` (RESTRICTIVE)
- `points_transactions_read`
- `points_transactions_read_scope_guard` (RESTRICTIVE)
- `points_store_operators_read`
- `points_store_operators_read_scope_guard` (RESTRICTIVE)
- `points_season_resets_admin_read`

`public.points_reset_attempts` has RLS enabled and no client policy; it is service-role-only.

### Grants and revocations

**Tables:**

- `points_seasons`, `points_transactions`: revoke ALL from PUBLIC, anon, authenticated; grant SELECT to authenticated and ALL to service_role. Also revoke TRUNCATE on `points_transactions` from PUBLIC, anon, authenticated, service_role.
- `points_store_operators`: revoke ALL from PUBLIC, anon, authenticated; grant SELECT to authenticated.
- `points_season_resets`: revoke ALL from PUBLIC, anon, authenticated; grant SELECT to authenticated and ALL to service_role.
- `points_reset_attempts`: revoke ALL from PUBLIC, anon, authenticated; grant ALL to service_role.
- Pre-existing `spiritual_notebook_submissions`: revoke UPDATE and DELETE from PUBLIC, anon, authenticated (original ACL not present in repo; see rollback warning).

**Private functions:** all eight private functions explicitly revoke ALL from PUBLIC, anon, authenticated, and service_role.

**Public function execution:**

- `reconcile_spiritual_notebook_points(uuid)`: EXECUTE to service_role; revoked from PUBLIC, anon, authenticated.
- `get_student_points_balance(uuid,uuid)`, `get_points_transaction_history(uuid,uuid,integer,integer)`: EXECUTE to authenticated; revoked from PUBLIC and anon.
- `reset_points_season(uuid)`: EXECUTE to service_role; revoked from PUBLIC, anon, authenticated.
- POS grant/revoke, lookup, spend, undo, and cashier-history RPCs: EXECUTE to authenticated; revoked from PUBLIC, anon, authenticated, service_role.
- `get_points_seasons(uuid)`, `get_points_analytics(uuid,text,uuid,boolean)`, `get_points_cards_data(uuid,uuid,uuid[])`: EXECUTE to authenticated; revoked from PUBLIC and anon.
- `reset_points_season_for_actor(uuid,uuid)`: EXECUTE to service_role; revoked from PUBLIC, anon, authenticated.

## Appendix 2 — Repository details not determinable from source

- The actual UAT/production Supabase project ref, database URL, keys, deployed migration state, and Edge Function deployment state are environment secrets/runtime state and are not in the repository.
- The committed Edge Function default CORS origin is `https://church-services-management.web.app`; any separate UAT hostname must be supplied by the release owner.
- The repository does not preserve the pre-migration ACL of `public.spiritual_notebook_submissions`; a safe automatic privilege restoration cannot be generated.
- A production backup's existence, timestamp, retention, and restore test cannot be verified from source.
- The POS SQL test includes the two-session concurrency procedure as a manual test; the repository does not contain an automated parallel-session harness.
- Actual printer compatibility, printed QR readability, phone camera behavior, and the live deployment's browser origin require hands-on UAT.
