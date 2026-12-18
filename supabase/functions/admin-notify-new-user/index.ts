import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";
import { importPKCS8, SignJWT } from "npm:jose@5.10.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "method_not_allowed" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const bearer = authorization.replace(/^Bearer\s+/i, "").trim();
  if (!bearer) return reply({ error: "unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return reply({ error: "server_configuration_error" }, 503);
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  // Use the service-role client only inside this server-side Edge Function.
  // The key is read from the function environment and is never sent to the app.
  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser(bearer);
  const user = authData.user;
  if (authError || !user) return reply({ error: "unauthorized" }, 401);

  const provider = String(user.app_metadata?.provider ?? "").toLowerCase();
  // Phone OTP already records every attempt and sends its own first-registration alert.
  if (provider === "phone" || (user.phone && provider !== "google")) {
    return reply({ ok: true, skipped: "handled_by_phone_otp" });
  }

  const createdAt = Date.parse(user.created_at ?? "");
  const ageMs = Date.now() - createdAt;
  const isNewUser = Number.isFinite(createdAt) && ageMs >= -60_000 && ageMs <= 10 * 60_000;

  const existingNewUser = isNewUser
    ? await admin.from("login_events")
        .select("id")
        .eq("user_id", user.id)
        .eq("success", true)
        .eq("is_new_user", true)
        .limit(1)
        .maybeSingle()
    : { data: null, error: null };
  if (existingNewUser.error) return reply({ error: "audit_lookup_failed" }, 500);
  if (existingNewUser.data) return reply({ ok: true, duplicate: true });

  const phone = user.phone ?? null;
  const email = user.email ?? null;
  const method = provider === "google" ? "google" : "other";

  const inserted = await admin.from("login_events").insert({
    user_id: user.id,
    phone_e164: phone,
    email,
    method,
    success: true,
    is_new_user: isNewUser,
  });
  if (inserted.error) {
    if (inserted.error.code === "23505") return reply({ ok: true, duplicate: true });
    console.error("Login audit insert failed", inserted.error.code);
    return reply({ error: "audit_insert_failed" }, 500);
  }

  if (!isNewUser) return reply({ ok: true, recorded: true, new_user: false });

  try {
    const admins = await admin.from("profiles").select("id").eq("is_admin", true);
    if (admins.error) throw new Error("admin_lookup_failed");
    const recipients = [...new Set((admins.data ?? []).map((row) => String(row.id)))]
      .filter((id) => id !== user.id);
    if (!recipients.length) return reply({ ok: true, recorded: true, devices: 0 });

    const tokens = await admin.from("push_tokens")
      .select("id,token")
      .in("user_id", recipients)
      .eq("enabled", true);
    if (tokens.error) throw new Error("push_token_lookup_failed");
    if (!tokens.data?.length) return reply({ ok: true, recorded: true, devices: 0 });

    const rawService = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
    if (!rawService) throw new Error("firebase_service_account_missing");
    const service = JSON.parse(rawService);
    const projectId = String(service.project_id ?? "");
    const clientEmail = String(service.client_email ?? "");
    const privateKey = String(service.private_key ?? "").replace(/\\n/g, "\n");
    if (!projectId || !clientEmail || !privateKey) throw new Error("firebase_service_account_invalid");

    const now = Math.floor(Date.now() / 1000);
    const key = await importPKCS8(privateKey, "RS256");
    const assertion = await new SignJWT({
      scope: "https://www.googleapis.com/auth/firebase.messaging",
    }).setProtectedHeader({ alg: "RS256", typ: "JWT" })
      .setIssuer(clientEmail).setSubject(clientEmail)
      .setAudience("https://oauth2.googleapis.com/token")
      .setIssuedAt(now).setExpirationTime(now + 3600).sign(key);

    const oauth = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      signal: AbortSignal.timeout(10000),
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion,
      }),
    });
    const oauthBody = await oauth.json().catch(() => ({}));
    if (!oauth.ok || !oauthBody.access_token) throw new Error("firebase_oauth_failed");

    const display = phone || email || user.id;
    const results = await Promise.allSettled(tokens.data.map(async (row) => {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${oauthBody.access_token}`,
            "Content-Type": "application/json",
          },
          signal: AbortSignal.timeout(10000),
          body: JSON.stringify({
            message: {
              token: row.token,
              notification: {
                title: "مستخدم جديد في PhoneK",
                body: `تم إنشاء حساب جديد: ${display}`,
              },
              data: { type: "new_user_registration", user_id: user.id },
              android: {
                priority: "HIGH",
                notification: { channel_id: "phonek_alerts_v2", sound: "default" },
              },
            },
          }),
        },
      );
      if (!response.ok) {
        const details = await response.json().catch(() => ({}));
        const invalid = details?.error?.details?.some(
          (item: Record<string, unknown>) => item?.errorCode === "UNREGISTERED",
        );
        if (invalid) {
          await admin.from("push_tokens").update({ enabled: false }).eq("id", row.id);
        }
        throw new Error(`fcm_send_failed_${response.status}`);
      }
    }));
    const failed = results.filter((result) => result.status === "rejected").length;
    return reply({ ok: true, recorded: true, devices: tokens.data.length - failed, failed });
  } catch (error) {
    console.error("New-user push delivery failed", error instanceof Error ? error.message : "unknown");
    return reply({ ok: true, recorded: true, push_error: "delivery_failed" });
  }
});
