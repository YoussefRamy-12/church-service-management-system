import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const allowedOrigins = new Set(
  (Deno.env.get("RESET_POINTS_ALLOWED_ORIGINS") ??
    "https://church-services-management.web.app")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean),
);

const corsHeaders = {
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function json(status: number, payload: Record<string, unknown>, origin?: string) {
  const headers = new Headers({
    ...corsHeaders,
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
  }
  return new Response(JSON.stringify(payload), { status, headers });
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get("Origin") ?? undefined;
  if (origin && !allowedOrigins.has(origin)) {
    return json(403, { error: "ORIGIN_NOT_ALLOWED" });
  }
  if (request.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) {
      return json(403, { error: "ORIGIN_NOT_ALLOWED" });
    }
    return new Response("ok", {
      status: 200,
      headers: {
        ...corsHeaders,
        ...(origin && allowedOrigins.has(origin) ? { "Access-Control-Allow-Origin": origin } : {}),
      },
    });
  }
  if (request.method !== "POST") {
    return json(405, { error: "METHOD_NOT_ALLOWED" }, origin);
  }

  try {
    const authorization = request.headers.get("Authorization") ?? "";
    const match = authorization.match(/^Bearer\s+(.+)$/i);
    if (!match) return json(401, { error: "NOT_SIGNED_IN" }, origin);
    const jwt = match[1];

    const authClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const { data: userData, error: userError } = await authClient.auth.getUser(jwt);
    const user = userData.user;
    if (userError || !user?.id || !user.email) {
      return json(401, { error: "NOT_SIGNED_IN" }, origin);
    }

    let body: { service_id?: unknown; password?: unknown; confirmation?: unknown };
    try {
      body = await request.json();
    } catch {
      return json(400, { error: "INVALID_REQUEST" }, origin);
    }
    const serviceId = typeof body.service_id === "string" ? body.service_id.trim() : "";
    const password = typeof body.password === "string" ? body.password : "";
    const confirmation = typeof body.confirmation === "string" ? body.confirmation.trim() : "";
    if (
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(serviceId) ||
      !password ||
      !confirmation
    ) {
      return json(400, { error: "INVALID_REQUEST" }, origin);
    }

    const serviceClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });

    const cutoff = new Date(Date.now() - 15 * 60 * 1000).toISOString();
    const { count, error: throttleError } = await serviceClient
      .from("points_reset_attempts")
      .select("id", { count: "exact", head: true })
      .eq("user_id", user.id)
      .eq("service_id", serviceId)
      .eq("succeeded", false)
      .gte("attempted_at", cutoff);
    if (throttleError) return json(500, { error: "UNEXPECTED_ERROR" }, origin);
    if ((count ?? 0) >= 5) {
      return json(429, { error: "TOO_MANY_ATTEMPTS" }, origin);
    }

    // A separate anonymous client verifies the password without touching the
    // caller's authenticated session held by the Flutter application.
    const passwordClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const { error: passwordError } = await passwordClient.auth.signInWithPassword({
      email: user.email,
      password,
    });
    const attempt = await serviceClient.from("points_reset_attempts").insert({
      user_id: user.id,
      service_id: serviceId,
      succeeded: !passwordError,
    });
    if (attempt.error) return json(500, { error: "UNEXPECTED_ERROR" }, origin);
    if (passwordError) {
      return json(401, { error: "PASSWORD_VERIFICATION_FAILED" }, origin);
    }

    // Do not reveal service names to authenticated users who cannot administer it.
    const [{ data: admin }, { data: servant }, { data: service, error: serviceError }] =
      await Promise.all([
        serviceClient
          .from("system_administrators")
          .select("auth_user_id")
          .eq("auth_user_id", user.id)
          .eq("status", "active")
          .maybeSingle(),
        serviceClient
          .from("servant_profiles")
          .select("auth_user_id")
          .eq("auth_user_id", user.id)
          .eq("service_id", serviceId)
          .eq("account_status", "active")
          .in("role", ["overall_leader", "overall_helper"])
          .maybeSingle(),
        serviceClient.from("services").select("name").eq("id", serviceId).maybeSingle(),
      ]);
    if (serviceError) return json(500, { error: "UNEXPECTED_ERROR" }, origin);
    if (!admin && !servant) return json(403, { error: "NOT_AUTHORIZED" }, origin);
    if (!service) return json(400, { error: "SERVICE_NOT_FOUND" }, origin);
    if (confirmation !== service.name) {
      return json(400, { error: "SERVICE_NAME_MISMATCH" }, origin);
    }

    const { data: resetData, error: resetError } = await serviceClient.rpc(
      "reset_points_season_for_actor",
      { p_service_id: serviceId, p_actor: user.id },
    );
    if (resetError) {
      if (resetError.code === "42501" || resetError.message.includes("points_season_reset_not_authorized")) {
        return json(403, { error: "NOT_AUTHORIZED" }, origin);
      }
      if (resetError.code === "P0002" || resetError.message.includes("open_points_season_not_found")) {
        return json(409, { error: "NO_OPEN_SEASON" }, origin);
      }
      return json(500, { error: "UNEXPECTED_ERROR" }, origin);
    }
    const row = Array.isArray(resetData) ? resetData[0] : resetData;
    if (!row?.new_season_id) return json(500, { error: "UNEXPECTED_ERROR" }, origin);
    return json(200, {
      new_season_id: row.new_season_id,
      students_with_balance: Number(row.students_with_balance ?? 0),
      points_cleared: Number(row.points_cleared ?? 0),
    }, origin);
  } catch {
    return json(500, { error: "UNEXPECTED_ERROR" }, origin);
  }
});
