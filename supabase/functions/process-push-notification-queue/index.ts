import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";
import { importPKCS8, SignJWT } from "npm:jose@5.10.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://phonek.app",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Job = {
  id: string;
  message_id: string;
  thread_id: string;
  sender_id: string;
  recipient_id: string;
  push_token_id: string;
  attempt_count: number;
  lease_token: string;
};

function json(data: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function delay(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function fetchWithTimeout(
  input: string | URL,
  init: RequestInit,
  timeoutMs = 10000,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(input, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function getFirebaseAccessToken() {
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL");
  const privateKey = Deno.env.get("FIREBASE_PRIVATE_KEY")?.replace(/\\n/g, "\n");
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error("firebase_configuration_missing");
  }

  const now = Math.floor(Date.now() / 1000);
  const key = await importPKCS8(privateKey, "RS256");
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(clientEmail)
    .setSubject(clientEmail)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);

  const response = await fetchWithTimeout(
    "https://oauth2.googleapis.com/token",
    {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion,
      }),
    },
    10000,
  );
  const body = await response.json().catch(() => ({}));
  if (!response.ok || !body.access_token) throw new Error("firebase_oauth_failed");
  return { accessToken: body.access_token as string, projectId };
}

async function sendToFcm(
  projectId: string,
  accessToken: string,
  registrationToken: string,
  message: Record<string, unknown>,
) {
  const url = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const response = await fetchWithTimeout(url, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ message: { ...message, token: registrationToken } }),
      });

      if (response.ok) return { ok: true, invalidToken: false, retryable: false };

      const body = await response.json().catch(() => ({}));
      const details = Array.isArray(body?.error?.details) ? body.error.details : [];
      const providerCode = details.find((item: Record<string, unknown>) =>
        typeof item?.errorCode === "string"
      )?.errorCode;
      const invalidToken = providerCode === "UNREGISTERED";
      if (invalidToken) return { ok: false, invalidToken: true, retryable: false };

      const retryable = response.status === 429 || response.status >= 500;
      if (!retryable || attempt === 2) {
        return { ok: false, invalidToken: false, retryable };
      }
    } catch (_) {
      if (attempt === 2) return { ok: false, invalidToken: false, retryable: true };
    }
    await delay(250 * (2 ** attempt));
  }
  return { ok: false, invalidToken: false, retryable: true };
}

Deno.serve(async (req) => {
  const requestId = crypto.randomUUID();
  const startedAt = Date.now();

  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);

  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization") ?? "";
  const bearer = authorization.replace(/^Bearer\s+/i, "").trim();
  if (!serviceRoleKey || bearer !== serviceRoleKey) {
    return json({ success: false, error: "service_role_required" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!supabaseUrl) return json({ success: false, error: "server_configuration_error" }, 500);
  const admin = createClient(supabaseUrl, serviceRoleKey);

  // Persistent circuit state is stored in Postgres, not isolate memory, so
  // concurrent Edge Function instances share the same open/half-open decision.
  const { data: circuitAllowed, error: circuitError } = await admin.rpc(
    "try_acquire_provider_circuit",
    { p_provider: "fcm" },
  );
  if (circuitError) {
    console.error(JSON.stringify({
      event: "phonek_push_circuit_check_failed",
      request_id: requestId,
      code: circuitError.code ?? "unknown",
    }));
    return json({ success: false, error: "circuit_check_failed", request_id: requestId }, 503);
  }
  if (circuitAllowed !== true) {
    console.warn(JSON.stringify({
      event: "phonek_push_circuit_open",
      request_id: requestId,
    }));
    return json({ success: false, error: "provider_circuit_open", request_id: requestId }, 503);
  }

  const { data: claimed, error: claimError } = await admin.rpc(
    "claim_push_notification_jobs_v2",
    { p_limit: 10 },
  );
  if (claimError) {
    console.error(JSON.stringify({
      event: "phonek_push_queue_claim_failed",
      request_id: requestId,
      code: claimError.code ?? "unknown",
    }));
    return json({ success: false, error: "queue_claim_failed", request_id: requestId }, 500);
  }

  const jobs = (claimed ?? []) as Job[];
  if (jobs.length === 0) {
    return json({ success: true, claimed: 0, processed: 0, request_id: requestId });
  }

  let credentials: { accessToken: string; projectId: string };
  try {
    credentials = await getFirebaseAccessToken();
  } catch (_) {
    await admin.rpc("record_provider_circuit_result", {
      p_provider: "fcm",
      p_success: false,
      p_error_code: "provider_auth_unavailable",
    });
    await Promise.all(jobs.map((job) =>
      admin.rpc("fail_push_notification_job_v2", {
        p_job_id: job.id,
        p_lease_token: job.lease_token,
        p_error_code: "provider_auth_unavailable",
        p_retryable: true,
      })
    ));
    console.error(JSON.stringify({
      event: "phonek_push_queue_provider_auth_failed",
      request_id: requestId,
      claimed: jobs.length,
    }));
    return json({
      success: false,
      claimed: jobs.length,
      deferred: jobs.length,
      request_id: requestId,
    }, 503);
  }

  const messageIds = [...new Set(jobs.map((job) => job.message_id))];
  const tokenIds = [...new Set(jobs.map((job) => job.push_token_id))];
  const senderIds = [...new Set(jobs.map((job) => job.sender_id))];

  const [messageResult, tokenResult, senderResult] = await Promise.all([
    admin.from("chat_messages")
      .select("id, text, type, offer_amount")
      .in("id", messageIds),
    admin.from("push_tokens")
      .select("id, user_id, token, enabled")
      .in("id", tokenIds),
    admin.from("public_seller_cards")
      .select("id, name")
      .in("id", senderIds),
  ]);

  if (messageResult.error || tokenResult.error || senderResult.error) {
    await Promise.all(jobs.map((job) =>
      admin.rpc("fail_push_notification_job_v2", {
        p_job_id: job.id,
          p_lease_token: job.lease_token,
        p_error_code: "queue_payload_lookup_failed",
        p_retryable: true,
      })
    ));
    return json({ success: false, error: "queue_payload_lookup_failed", request_id: requestId }, 503);
  }

  const messages = new Map((messageResult.data ?? []).map((row) => [row.id, row] as const));
  const tokens = new Map((tokenResult.data ?? []).map((row) => [row.id, row] as const));
  const senders = new Map((senderResult.data ?? []).map((row) => [row.id, row] as const));

  let sent = 0;
  let failed = 0;
  let deferred = 0;
  let invalidTokens = 0;
  let retryableFailures = 0;
  let fcmRequests = 0;

  // Per-device jobs make retries idempotent at the device level: a successful
  // device is marked sent and is not resent when another device fails.
  for (let offset = 0; offset < jobs.length; offset += 5) {
    const batch = jobs.slice(offset, offset + 5);
    await Promise.all(batch.map(async (job) => {
      const message = messages.get(job.message_id);
      const tokenRow = tokens.get(job.push_token_id);
      const sender = senders.get(job.sender_id);

      if (!message || !tokenRow || !tokenRow.enabled || !tokenRow.token) {
        await admin.rpc("fail_push_notification_job_v2", {
          p_job_id: job.id,
          p_lease_token: job.lease_token,
          p_error_code: "message_or_token_unavailable",
          p_retryable: false,
        });
        failed++;
        return;
      }

      const type = String(message.type ?? "text");
      const offerAmount = Number(message.offer_amount ?? 0);
      const body = type === "offer" && offerAmount > 0
        ? `أرسل لك عرضاً بقيمة ${offerAmount} جنيه`
        : String(message.text ?? "").trim() || "أرسل لك رسالة جديدة";

      fcmRequests++;
      const result = await sendToFcm(
        credentials.projectId,
        credentials.accessToken,
        String(tokenRow.token),
        {
          notification: {
            title: `رسالة من ${String(sender?.name ?? "مستخدم PhoneK")}`,
            body,
          },
          data: {
            thread_id: job.thread_id,
            message_id: job.message_id,
            type,
          },
          android: {
            priority: "high",
            notification: { channel_id: "phonek_alerts_v2" },
          },
        },
      );

      if (result.ok) {
        const { data: completed, error } = await admin.rpc("complete_push_notification_job_v2", {
          p_job_id: job.id,
          p_lease_token: job.lease_token,
        });
        if (error || completed !== true) {
          // The lease will expire and the job will be retried. The unique
          // per-device job key prevents a second outbox row being created.
          deferred++;
        } else {
          sent++;
        }
        return;
      }

      if (result.retryable) {
        retryableFailures++;
        // Count each failed provider request, not merely one failed batch.
        await admin.rpc("record_provider_circuit_result", {
          p_provider: "fcm",
          p_success: false,
          p_error_code: "fcm_transient_failure",
        });
      }

      if (result.invalidToken) {
        await admin.from("push_tokens")
          .update({ enabled: false })
          .eq("id", job.push_token_id);
        invalidTokens++;
      }

      const { data: state } = await admin.rpc("fail_push_notification_job_v2", {
        p_job_id: job.id,
          p_lease_token: job.lease_token,
        p_error_code: result.invalidToken
          ? "fcm_unregistered"
          : result.retryable ? "fcm_transient_failure" : "fcm_rejected",
        p_retryable: result.retryable,
      });

      if (state === "pending") deferred++;
      else failed++;
    }));
  }

  if (retryableFailures === 0 && fcmRequests > 0) {
    // A non-retryable 4xx still proves the provider is reachable; invalid
    // registration tokens are device failures, not a provider outage.
    await admin.rpc("record_provider_circuit_result", {
      p_provider: "fcm",
      p_success: true,
      p_error_code: null,
    });
  }

  const elapsedMs = Date.now() - startedAt;
  console.log(JSON.stringify({
    event: "phonek_push_queue_batch_completed",
    request_id: requestId,
    claimed: jobs.length,
    sent,
    failed,
    deferred,
    invalid_tokens: invalidTokens,
    retryable_failures: retryableFailures,
    elapsed_ms: elapsedMs,
  }));

  return json({
    success: failed === 0,
    claimed: jobs.length,
    sent,
    failed,
    deferred,
    invalid_tokens: invalidTokens,
    retryable_failures: retryableFailures,
    request_id: requestId,
  });
});
