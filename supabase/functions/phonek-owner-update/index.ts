import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store, max-age=0" },
  });

function releaseAssetPath(value: unknown): string | null {
  if (typeof value !== "string") return null;
  try {
    const url = new URL(value);
    const prefix = "/alhmeemzool-ops/phonek-app/releases/download/";
    if (url.protocol !== "https:" || url.hostname !== "github.com" ||
        !url.pathname.startsWith(prefix) || url.search || url.hash) return null;
    const parts = url.pathname.slice(prefix.length).split("/");
    if (parts.length !== 2) return null;
    const [tag, file] = parts;
    if (!/^[A-Za-z0-9._-]{1,100}$/.test(tag) ||
        !/^[A-Za-z0-9._-]{1,160}$/.test(file)) return null;
    return `releases/${tag}/${file}`;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) return json({ error: "server_not_configured" }, 503);

    const authorization = req.headers.get("Authorization") ?? "";
    const tokenMatch = /^Bearer\s+(.+)$/i.exec(authorization);
    if (!tokenMatch) return json({ error: "unauthorized" }, 401);

    const authClient = createClient(url, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(tokenMatch[1]);
    if (authError || !authData.user) return json({ error: "unauthorized" }, 401);

    const body = await req.json().catch(() => null);
    const deviceId = body?.deviceId;
    if (typeof deviceId !== "string" || !/^[a-f0-9]{64}$/i.test(deviceId)) {
      return json({ error: "invalid_device" }, 400);
    }

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: policy, error: policyError } = await admin
      .from("app_update_policy")
      .select("mode, owner_user_id, owner_device_id")
      .eq("singleton", true)
      .maybeSingle();
    if (policyError) return json({ error: "policy_unavailable" }, 503);
    if (!policy || policy.mode !== "private") return json({ error: "private_channel_disabled" }, 403);
    if (authData.user.id !== policy.owner_user_id || deviceId !== policy.owner_device_id) {
      return json({ error: "forbidden" }, 403);
    }

    const { data: manifestFile, error: manifestError } = await admin.storage
      .from("phonek-owner-updates")
      .download("manifest.json");
    if (manifestError || !manifestFile) return json({ error: "manifest_unavailable" }, 503);
    const manifest = JSON.parse(await manifestFile.text());
    if (!Number.isInteger(manifest.versionCode) ||
        typeof manifest.versionName !== "string" ||
        typeof manifest.sha256 !== "string" ||
        !/^[a-f0-9]{64}$/i.test(manifest.sha256)) {
      return json({ error: "invalid_manifest" }, 500);
    }

    const signAsset = async (rawUrl: unknown) => {
      const path = releaseAssetPath(rawUrl);
      if (!path) throw new Error("invalid_asset_reference");
      const { data, error } = await admin.storage
        .from("phonek-owner-updates")
        .createSignedUrl(path, 15 * 60, { download: true });
      if (error || !data?.signedUrl) throw new Error("asset_signing_failed");
      return data.signedUrl;
    };

    manifest.apkUrl = await signAsset(manifest.apkUrl);
    if (manifest.patchUrl) manifest.patchUrl = await signAsset(manifest.patchUrl);
    if (Array.isArray(manifest.patches)) {
      manifest.patches = await Promise.all(manifest.patches.map(async (patch: Record<string, unknown>) => ({
        ...patch,
        url: await signAsset(patch.url),
      })));
    }
    if (Array.isArray(manifest.history)) delete manifest.history;
    return json(manifest);
  } catch (error) {
    console.error("phonek-owner-update error", error);
    return json({ error: "update_service_unavailable" }, 500);
  }
});
