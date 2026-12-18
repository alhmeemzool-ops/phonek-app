import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.57.0';
import { importPKCS8, SignJWT } from 'npm:jose@5.10.0';

const corsHeaders = {
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Vary': 'Origin',
};

const json = (
  body: unknown,
  status = 200,
  headers: Record<string, string> = corsHeaders,
) => new Response(JSON.stringify(body), {
  status,
  headers: { ...headers, 'Content-Type': 'application/json' },
});

const normalizePhone = (value: string): string | null => {
  const digits = value
    .replace(/[٠-٩]/g, (digit) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(digit)))
    .replace(/[۰-۹]/g, (digit) => String('۰۱۲۳۴۵۶۷۸۹'.indexOf(digit)))
    .replace(/[^0-9]/g, '');
  if (digits.length < 8 || digits.length > 15) return null;
  return `+${digits}`;
};

async function readBoundedBody(req: Request, maxBytes: number): Promise<string | null> {
  const reader = req.body?.getReader();
  if (!reader) return '';
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    totalBytes += value.byteLength;
    if (totalBytes > maxBytes) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const body = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(body);
}

const normalizeOtp = (value: string) => value
  .replace(/[٠-٩]/g, (digit) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(digit)))
  .replace(/[۰-۹]/g, (digit) => String('۰۱۲۳۴۵۶۷۸۹'.indexOf(digit)));

const hashOtp = async (value: string, secret: string) => {
  const data = new TextEncoder().encode(`${secret}:${value}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, '0')).join('');
};

const randomOtp = () => {
  const range = 900_000;
  const limit = Math.floor(0x1_0000_0000 / range) * range;
  const bytes = new Uint32Array(1);
  let value: number;
  do {
    crypto.getRandomValues(bytes);
    value = bytes[0];
  } while (value >= limit);
  return String(100_000 + (value % range));
};

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { autoRefreshToken: false, persistSession: false } },
);

async function logLogin(userId: string | null, phoneE164: string, success: boolean, isNewUser = false) {
  const result = await admin.from('login_events').insert({
    user_id: userId,
    phone_e164: phoneE164,
    method: 'whatsapp_otp',
    success,
    is_new_user: isNewUser,
  });
  if (result.error) console.error('Login audit insert failed', result.error.code);
}


async function notifyAdminsOfNewUser(phoneE164: string, userId: string) {
  try {
    // Reuse the exact Firebase secret already used by PhoneK's active push function.
    const rawService = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');
    if (!rawService) {
      console.error('New-user push skipped: Firebase service account secret missing');
      return;
    }
    const service = JSON.parse(rawService);
    const projectId = String(service.project_id ?? '');
    const clientEmail = String(service.client_email ?? '');
    const privateKey = String(service.private_key ?? '').replace(/\\n/g, '\n');
    if (!projectId || !clientEmail || !privateKey) {
      console.error('New-user push skipped: Firebase service account incomplete');
      return;
    }

    const admins = await admin.from('profiles').select('id').eq('is_admin', true);
    if (admins.error) return;
    const adminIds = new Set<string>((admins.data ?? []).map((row) => String(row.id)));
    // Match the same server-side admin identities accepted by public.is_admin().
    const authUsers = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
    if (!authUsers.error) {
      for (const account of authUsers.data.users) {
        const metadataRole = String(account.app_metadata?.role ?? '').toLowerCase();
        if (metadataRole === 'admin' || (account.email ?? '').toLowerCase() === 'alhmeemzool@gmail.com') {
          adminIds.add(account.id);
        }
      }
    }
    const recipients = [...adminIds].filter((id) => id !== userId);
    if (!recipients.length) return;

    const tokens = await admin.from('push_tokens')
      .select('id,token,user_id')
      .in('user_id', recipients)
      .eq('enabled', true);
    if (tokens.error || !tokens.data?.length) return;

    const now = Math.floor(Date.now() / 1000);
    const key = await importPKCS8(privateKey, 'RS256');
    const assertion = await new SignJWT({
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
    }).setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
      .setIssuer(clientEmail).setSubject(clientEmail)
      .setAudience('https://oauth2.googleapis.com/token')
      .setIssuedAt(now).setExpirationTime(now + 3600).sign(key);

    const oauth = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      signal: AbortSignal.timeout(10000),
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion,
      }),
    });
    const oauthBody = await oauth.json();
    if (!oauth.ok || !oauthBody.access_token) throw new Error('Firebase OAuth failed');

    const results = await Promise.allSettled(tokens.data.map(async (row) => {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${oauthBody.access_token}`,
            'Content-Type': 'application/json',
          },
          signal: AbortSignal.timeout(10000),
          body: JSON.stringify({
            message: {
              token: row.token,
              notification: {
                title: 'مستخدم جديد في PhoneK',
                body: `تم تسجيل حساب جديد بالرقم ${phoneE164}`,
              },
              data: { type: 'new_user_registration', user_id: userId },
              android: { priority: 'high', notification: { channel_id: 'phonek_alerts_v2' } },
            },
          }),
        },
      );
      if (!response.ok) {
        const details = await response.json().catch(() => ({}));
        if (details?.error?.details?.some((item: Record<string, unknown>) => item?.errorCode === 'UNREGISTERED')) {
          await admin.from('push_tokens').update({ enabled: false }).eq('id', row.id);
        }
        throw new Error(`FCM send failed: ${response.status}`);
      }
    }));
    const failures = results.filter((result) => result.status === 'rejected').length;
    if (failures) console.error('Some admin new-user pushes failed', failures);
  } catch (error) {
    console.error('Admin new-user notification failed', error instanceof Error ? error.message : 'unknown');
  }
}

async function consumeQuota(key: string, secret: string, windowSeconds: number, maxRequests: number) {
  const keyHash = await hashOtp(key, secret);
  const result = await admin.rpc('consume_otp_ip_quota', {
    p_key_hash: keyHash,
    p_window_seconds: windowSeconds,
    p_max_requests: maxRequests,
  });
  if (result.error) throw new Error('OTP quota service unavailable');
  return result.data === true;
}

async function sendWhatsAppOtp(phone: string, code: string) {
  const token = Deno.env.get('WHATSAPP_ACCESS_TOKEN');
  const phoneNumberId = Deno.env.get('WHATSAPP_PHONE_NUMBER_ID');
  const template = Deno.env.get('WHATSAPP_OTP_TEMPLATE') ?? 'phonek_otp';
  const language = Deno.env.get('WHATSAPP_OTP_LANG') ?? 'en_US';
  const graphVersion = Deno.env.get('WHATSAPP_GRAPH_VERSION') ?? 'v23.0';
  if (!token || !phoneNumberId) throw new Error('WhatsApp integration is not configured');

  const response = await fetch(`https://graph.facebook.com/${graphVersion}/${phoneNumberId}/messages`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    signal: AbortSignal.timeout(10_000),
    body: JSON.stringify({
      messaging_product: 'whatsapp',
      to: phone.replace('+', ''),
      type: 'template',
      template: {
        name: template,
        language: { code: language },
        components: [{ type: 'body', parameters: [{ type: 'text', text: code }] }],
      },
    }),
  });

  if (!response.ok) {
    console.error('WhatsApp send failed', JSON.stringify({ status: response.status }));
    throw new Error('تعذر إرسال رمز التحقق عبر WhatsApp');
  }
}

Deno.serve(async (req) => {
  const requestId = crypto.randomUUID();
  const origin = req.headers.get('origin');
  const allowedOrigins = new Set(
    (Deno.env.get('PHONEK_ALLOWED_ORIGINS') ?? '')
      .split(',')
      .map((value) => value.trim())
      .filter(Boolean),
  );
  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: 'Origin not allowed' }, 403, { 'Vary': 'Origin' });
  }
  const responseHeaders = origin
    ? { ...corsHeaders, 'Access-Control-Allow-Origin': origin }
    : corsHeaders;
  const reply = (body: unknown, status = 200) => json(body, status, responseHeaders);

  if (req.method === 'OPTIONS') return new Response('ok', { headers: responseHeaders });
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405);

  try {
    const contentType = (req.headers.get('content-type') ?? '').split(';')[0].trim().toLowerCase();
    if (contentType !== 'application/json') {
      return reply({ error: 'نوع الطلب غير مدعوم' }, 415);
    }

    const declaredLength = Number(req.headers.get('content-length') ?? '0');
    if (Number.isFinite(declaredLength) && declaredLength > 4096) {
      return reply({ error: 'حجم الطلب أكبر من المسموح' }, 413);
    }
    const rawBody = await readBoundedBody(req, 4096);
    if (rawBody === null) {
      return reply({ error: 'حجم الطلب أكبر من المسموح' }, 413);
    }

    let payload: Record<string, unknown>;
    try {
      const parsed: unknown = JSON.parse(rawBody);
      if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
        return reply({ error: 'بيانات الطلب غير صالحة' }, 400);
      }
      payload = parsed as Record<string, unknown>;
    } catch {
      return reply({ error: 'صيغة الطلب غير صالحة' }, 400);
    }

    const action = payload.action;
    if (action !== 'send' && action !== 'verify') {
      return reply({ error: 'إجراء غير معروف' }, 400);
    }
    if (typeof payload.phone !== 'string' || payload.phone.length > 32) {
      return reply({ error: 'رقم الهاتف غير صالح' }, 400);
    }

    const phoneE164 = normalizePhone(payload.phone);
    if (!phoneE164) return reply({ error: 'رقم الهاتف غير صالح' }, 400);
    let codeValue: string | null = null;
    if (action === 'verify') {
      if (typeof payload.code !== 'string' || payload.code.length > 12) {
        return reply({ error: 'رمز التحقق غير صالح' }, 400);
      }
      codeValue = normalizeOtp(payload.code);
      if (!/^\d{6}$/.test(codeValue)) {
        return reply({ error: 'رمز التحقق يجب أن يتكون من ستة أرقام' }, 400);
      }
    }

    const secret = Deno.env.get('PHONE_OTP_SECRET');
    if (!secret) return reply({ error: 'OTP service is not configured' }, 503);

    // Only trust Cloudflare's client-IP header when deployment explicitly
    // confirms that a Cloudflare proxy overwrites it. Otherwise clients can
    // spoof the header; per-phone quotas remain active by default.
    const trustCloudflareIp = Deno.env.get('PHONEK_TRUST_CF_CONNECTING_IP') === 'true';
    const sourceIp = trustCloudflareIp
      ? req.headers.get('cf-connecting-ip')?.trim() || null
      : null;

    if (action === 'send') {
      if (sourceIp && !await consumeQuota(`send-ip:${sourceIp}`, secret, 3600, 10)) {
        return reply({ error: 'تم تجاوز عدد طلبات التحقق. حاول لاحقاً' }, 429);
      }
      if (!await consumeQuota(`send-phone-hour:${phoneE164}`, secret, 3600, 5)) {
        return reply({ error: 'تم تجاوز عدد رموز التحقق لهذا الرقم. حاول لاحقاً' }, 429);
      }
      if (!await consumeQuota(`send-phone-cooldown:${phoneE164}`, secret, 60, 1)) {
        return reply({ error: 'انتظر دقيقة قبل طلب رمز جديد' }, 429);
      }

      const recent = await admin.from('phone_otp_challenges')
        .select('id,last_sent_at')
        .eq('phone_e164', phoneE164)
        .is('consumed_at', null)
        .gt('expires_at', new Date().toISOString())
        .order('created_at', { ascending: false })
        .limit(1);
      if (recent.error) throw new Error('OTP challenge lookup failed');
      if (recent.data?.[0]) {
        const elapsed = Date.now() - new Date(recent.data[0].last_sent_at).getTime();
        if (elapsed < 60_000) return reply({ error: 'انتظر دقيقة قبل طلب رمز جديد' }, 429);
      }

      const code = randomOtp();
      const codeHash = await hashOtp(code, secret);
      const now = new Date();
      const expires = new Date(now.getTime() + 5 * 60_000);

      const cancelled = await admin.from('phone_otp_challenges')
        .update({ consumed_at: now.toISOString() })
        .eq('phone_e164', phoneE164)
        .is('consumed_at', null);
      if (cancelled.error) throw new Error('OTP challenge update failed');

      const inserted = await admin.from('phone_otp_challenges').insert({
        phone_e164: phoneE164,
        code_hash: codeHash,
        purpose: 'login',
        expires_at: expires.toISOString(),
        last_sent_at: now.toISOString(),
      });
      if (inserted.error) throw new Error('OTP challenge creation failed');

      await sendWhatsAppOtp(phoneE164, code);
      return reply({ ok: true, expiresInSeconds: 300, resendAfterSeconds: 60 });
    }

    if (sourceIp && !await consumeQuota(`verify-ip:${sourceIp}`, secret, 3600, 30)) {
      return reply({ error: 'تم تجاوز عدد محاولات التحقق. حاول لاحقاً' }, 429);
    }
    if (!await consumeQuota(`verify-phone:${phoneE164}`, secret, 3600, 10)) {
      return reply({ error: 'تم تجاوز عدد محاولات التحقق لهذا الرقم' }, 429);
    }

    const rowResult = await admin.from('phone_otp_challenges')
      .select('id')
      .eq('phone_e164', phoneE164)
      .is('consumed_at', null)
      .gt('expires_at', new Date().toISOString())
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (rowResult.error) throw new Error('OTP challenge lookup failed');
    const challenge = rowResult.data;
    if (!challenge) {
      await logLogin(null, phoneE164, false);
      return reply({ error: 'لا يوجد رمز فعال أو انتهت صلاحيته' }, 400);
    }

    const candidateHash = await hashOtp(codeValue!, secret);
    const verification = await admin.rpc('verify_phone_otp_attempt', {
      p_challenge_id: challenge.id,
      p_candidate_hash: candidateHash,
    });
    if (verification.error) throw new Error('OTP verification service unavailable');

    const status = String(verification.data ?? '');
    if (status !== 'verified') {
      await logLogin(null, phoneE164, false);
      if (status === 'locked') {
        return reply({ error: 'تم تجاوز عدد المحاولات. اطلب رمزاً جديداً' }, 429);
      }
      if (status === 'invalid') {
        return reply({ error: 'رمز التحقق غير صحيح' }, 400);
      }
      return reply({ error: 'لا يوجد رمز فعال أو انتهت صلاحيته' }, 400);
    }

    const lookup = await admin.rpc('find_auth_user_by_phone', { p_phone: phoneE164 });
    if (lookup.error) throw new Error('Account lookup failed');
    const existingId = lookup.data as string | null;
    const temporaryPassword = `${crypto.randomUUID()}-${crypto.randomUUID()}`;
    let userId = existingId;
    const isNewUser = !existingId;

    if (!existingId) {
      const created = await admin.auth.admin.createUser({ phone: phoneE164, password: temporaryPassword, phone_confirm: true });
      if (created.error) throw new Error('Account creation failed');
      userId = created.data.user.id;
    } else {
      const updated = await admin.auth.admin.updateUserById(existingId, { password: temporaryPassword, phone_confirm: true });
      if (updated.error) throw new Error('Account session rotation failed');
    }

    // Keep the account ID non-null before profile, session, and audit operations.
    if (!userId) throw new Error('Account creation or lookup returned no user ID');

    const profile = await admin.from('profiles').upsert({ id: userId, phone: phoneE164, phone_verified: true }, { onConflict: 'id' });
    if (profile.error) throw new Error('Profile verification update failed');

    const tokenResponse = await fetch(`${Deno.env.get('SUPABASE_URL')}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: { apikey: Deno.env.get('SUPABASE_ANON_KEY')!, 'Content-Type': 'application/json' },
      signal: AbortSignal.timeout(10_000),
      body: JSON.stringify({ phone: phoneE164, password: temporaryPassword }),
    });
    const session = await tokenResponse.json();
    if (!tokenResponse.ok || !session.access_token || !session.refresh_token) {
      console.error('Phone OTP token exchange failed', JSON.stringify({ request_id: requestId, status: tokenResponse.status }));
      await logLogin(userId, phoneE164, false);
      return reply({ error: 'تم التحقق من الهاتف لكن تعذر إنشاء جلسة الدخول' }, 500);
    }
    await logLogin(userId, phoneE164, true, isNewUser);
    if (isNewUser) await notifyAdminsOfNewUser(phoneE164, userId);
    return reply({ ok: true, accessToken: session.access_token, refreshToken: session.refresh_token });
  } catch (error) {
    console.error('Phone OTP request failed', JSON.stringify({
      request_id: requestId,
      error_name: error instanceof Error ? error.name : 'unknown',
    }));
    return reply({ error: 'تعذر إكمال الطلب. حاول مرة أخرى لاحقاً' }, 500);
  }
});
