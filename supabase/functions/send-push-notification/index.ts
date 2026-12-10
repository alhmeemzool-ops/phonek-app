import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type PushRequest = {
  thread_id?: string;
  message_id?: string;
};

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
  const token = authorization?.replace(/^Bearer\\s+/i, "").trim();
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

  let payload: PushRequest;
  try {
    payload = await req.json();
  } catch (_) {
    return json({ success: false, error: "invalid_json" }, 400);
  }

  const threadId = payload.thread_id?.trim();
  const messageId = payload.message_id?.trim();
  if (!threadId || !messageId) {
    return json({ success: false, error: "thread_id_and_message_id_required" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey);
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
