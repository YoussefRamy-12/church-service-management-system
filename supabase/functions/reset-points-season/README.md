# Reset points season Edge Function

This function is the only application entry point for password-protected points-season resets. It verifies the caller's current password with a separate anonymous Supabase client, throttles failed password attempts, checks service-scoped administrator access, and invokes the service-role-only `reset_points_season_for_actor` RPC.

## Required environment variables

Set these in the Supabase project's Edge Function secrets:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `RESET_POINTS_ALLOWED_ORIGINS` — comma-separated exact browser origins allowed by CORS, including scheme and host and without trailing slashes. The safe default in code is `https://church-services-management.web.app`. Add additional approved Flutter Web origins explicitly (for example, a UAT hostname). Do not use `*`.

The function uses only these four environment variables. The service-role key must never be exposed to Flutter.

## Deploy (manual owner action at UAT)

Supabase Edge Functions enable JWT verification by default (`verify_jwt = true`), so no project-level `supabase/config.toml` override is required. Do not disable JWT verification for this function. Deployment is a manual step performed by the project owner during UAT, after reviewing and applying the database migrations in the approved environment.

Exact command:

```sh
supabase functions deploy reset-points-season --project-ref <ref>
```

## Manual curl test

Use a real signed-in administrator JWT and a disposable UAT service. The password is the current Supabase Auth password for the caller; the confirmation must exactly match the service name.

```sh
curl --request POST \
  --url "https://<project-ref>.supabase.co/functions/v1/reset-points-season" \
  --header "Authorization: Bearer <user-jwt>" \
  --header "apikey: <anon-key>" \
  --header "Content-Type: application/json" \
  --data '{
    "service_id": "<service-uuid>",
    "password": "<current-user-password>",
    "confirmation": "<exact-service-name>"
  }'
```

Expected success response:

```json
{
  "new_season_id": "<new-season-uuid>",
  "students_with_balance": 12,
  "points_cleared": 845
}
```

Also verify that an incorrect password returns `PASSWORD_VERIFICATION_FAILED`, the sixth failed password attempt within 15 minutes returns `TOO_MANY_ATTEMPTS`, and an unauthorized role receives `NOT_AUTHORIZED`. Never use a production service for destructive manual testing.

## Security notes

- Supabase Edge Function JWT verification remains enabled by the platform default (`verify_jwt = true`); there is no function-specific configuration override.
- The password verification client is separate and has persistence and refresh disabled. It never replaces the caller's app session.
- Passwords, email addresses, JWTs, and balance details are never logged.
- The audit trail is append-only from application clients; reset-attempt records are service-role-only.
- This function is not deployed by this change. The owner deploys it manually at UAT.
