import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type PushRequest = {
  thread_id: string;
  message_id: string;
};

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function json(data: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  const requestId = crypto.randomUUID();
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);

  const authorization = req.headers.get("Authorization");
  const token = authorization?.replace(/^Bearer\s+/i, "").trim();
  if (!token) return json({ success: false, error: "missing_jwt" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ success: false, error: "server_configuration_error" }, 500);
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !authData.user) {
    return json({ success: false, error: "invalid_jwt" }, 401);
  }

  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > 4096) {
    return json({ success: false, error: "payload_too_large" }, 413);
  }

  let parsed: unknown;
  try {
    const rawBody = await req.text();
    if (new TextEncoder().encode(rawBody).byteLength > 4096) {
      return json({ success: false, error: "payload_too_large" }, 413);
    }
    parsed = JSON.parse(rawBody);
  } catch (_) {
    return json({ success: false, error: "invalid_json" }, 400);
  }
  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    return json({ success: false, error: "invalid_payload" }, 400);
  }

  const payload = parsed as Record<string, unknown>;
  const threadId = typeof payload.thread_id === "string" ? payload.thread_id.trim() : "";
  const messageId = typeof payload.message_id === "string" ? payload.message_id.trim() : "";
  if (!UUID_PATTERN.test(threadId) || !UUID_PATTERN.test(messageId)) {
    return json({ success: false, error: "valid_thread_id_and_message_id_required" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey);
  const { data: withinLimit, error: rateLimitError } = await admin.rpc("consume_api_rate_limit", {
    p_actor_id: authData.user.id,
    p_action: "push_dispatch",
    p_window_seconds: 60,
    p_max_requests: 60,
  });
  if (rateLimitError) {
    console.error(JSON.stringify({ event: "phonek_push_rate_limit_unavailable", request_id: requestId, code: rateLimitError.code ?? "unknown" }));
    return json({ success: false, error: "rate_limit_unavailable", request_id: requestId }, 503);
  }
  if (withinLimit !== true) {
    return json({ success: false, error: "rate_limited", request_id: requestId }, 429);
  }
  const { data: thread, error: threadError } = await admin
    .from("chat_threads")
    .select("id, buyer_id, seller_id")
    .eq("id", threadId)
    .maybeSingle();

  if (threadError) return json({ success: false, error: "thread_lookup_failed" }, 500);
  if (!thread) return json({ success: false, error: "thread_not_found" }, 404);

  const senderId = authData.user.id;
  const buyerId = String(thread.buyer_id);
  const sellerId = String(thread.seller_id);
  if (senderId !== buyerId && senderId !== sellerId) {
    return json({ success: false, error: "not_a_thread_participant" }, 403);
  }

  const { data: message, error: messageError } = await admin
    .from("chat_messages")
    .select("id, thread_id, sender_id")
    .eq("id", messageId)
    .eq("thread_id", threadId)
    .maybeSingle();

  if (messageError) return json({ success: false, error: "message_lookup_failed" }, 500);
  if (!message) return json({ success: false, error: "message_not_found" }, 404);
  if (String(message.sender_id) !== senderId) {
    return json({ success: false, error: "message_sender_mismatch" }, 403);
  }

  // The AFTER INSERT trigger has already created one durable outbox row per
  // enabled recipient device in the same database transaction as the message.
  // Actual FCM delivery is performed by process-push-notification-queue.
  console.log(JSON.stringify({
    event: "phonek_push_job_accepted",
    request_id: requestId,
    message_id: messageId,
  }));

  return json({
    success: true,
    queued: true,
    message_id: messageId,
    request_id: requestId,
  }, 202);
});
