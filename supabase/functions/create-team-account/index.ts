// CueMap server-only team account provisioning.
// Deploy with JWT verification enabled. getUser() independently verifies the
// session. No caller-supplied user id or authorization claim is trusted.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status, headers: { ...cors, "Content-Type": "application/json" },
  });
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const permissions = new Set(["viewer", "editor", "admin"]);

function initialPassword(): string {
  // 192 bits of random entropy plus fixed character classes for password rules.
  const bytes = crypto.getRandomValues(new Uint8Array(24));
  return "Cm!" + Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("") + "A9";
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed." });
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return reply(401, { error: "Sign in first." });
  const token = authorization.slice(7);
  if (!token) return reply(401, { error: "Sign in first." });

  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !serviceKey) return reply(503, { error: "Account provisioning is not configured." });
  const scoped = createClient(url, anon, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  // Never attach the caller's Authorization header to this privileged client.
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  let createdId: string | undefined;
  let finalized = false;
  try {
    const { data: authData, error: authError } = await scoped.auth.getUser(token);
    if (authError || !authData.user) return reply(401, { error: "Session expired. Sign in again." });
    const actor = authData.user.id;

    let body: unknown;
    try { body = await req.json(); } catch { return reply(400, { error: "Invalid request." }); }
    if (body === null || typeof body !== "object" || Array.isArray(body)) return reply(400, { error: "Invalid request." });
    const fields = body as Record<string, unknown>;
    const team = typeof fields.team_id === "string" ? fields.team_id.toLowerCase() : "";
    const username = typeof fields.username === "string" ? fields.username.trim().toLowerCase() : "";
    const name = typeof fields.display_name === "string" ? fields.display_name.trim() : "";
    const permission = typeof fields.permission === "string" ? fields.permission : "";
    if (!uuid.test(team) || !/^[a-z0-9_]{3,32}$/.test(username)
        || name.length < 1 || name.length > 80 || !permissions.has(permission)) {
      return reply(400, { error: "Invalid team, username, name or permission." });
    }

    // Check authorization BEFORE creating an Auth user. The finalization
    // transaction also rechecks the current actor and team permission.
    const { data: canManage, error: accessError } = await scoped.rpc("team_access", { t: team, level: 3 });
    if (accessError || canManage !== true) return reply(403, { error: "Team administrator access required." });
    const { data: teamRow, error: teamError } = await scoped.from("teams").select("id").eq("id", team).maybeSingle();
    if (teamError || !teamRow) return reply(403, { error: "Team unavailable." });

    const password = initialPassword();
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email: `${username}@accounts.cuemap.invalid`,
      password,
      email_confirm: true,
      user_metadata: { username, display_name: name },
      app_metadata: { cuemap_provision: { actor, team_id: team, permission } },
    });
    if (createError || !created.user) {
      const conflict = ["email_exists", "user_already_exists"].includes(createError?.code ?? "");
      return reply(conflict ? 409 : 400, { error: conflict
        ? "That username is already in use. Add the existing member instead."
        : "The account could not be created. Check the username or contact the owner." });
    }
    createdId = created.user.id;

    const { error: finalizeError } = await admin.rpc("finalize_team_account", {
      p_actor: actor, p_team: team, p_target: createdId, p_permission: permission,
    });
    if (finalizeError) {
      // Never return credentials for a partially provisioned account.
      // Best-effort cleanup of precisely the account created by this request.
      const { error: cleanupError } = await admin.auth.admin.deleteUser(createdId);
      if (cleanupError) console.error("CueMap provisioning cleanup failed", createdId);
      createdId = undefined;
      return reply(409, { error: "Could not add the new account to the team. Contact the owner if the username remains reserved." });
    }
    finalized = true;
    // This response is the only time the generated initial password is shown.
    return reply(201, { user_id: createdId, username, initial_password: password, permission });
  } catch {
    if (createdId && !finalized) {
      try {
        const { error } = await admin.auth.admin.deleteUser(createdId);
        if (error) console.error("CueMap provisioning cleanup failed", createdId);
      } catch { console.error("CueMap provisioning cleanup failed", createdId); }
    }
    return reply(500, { error: "Account provisioning failed. Contact the owner if the username remains reserved." });
  }
});
