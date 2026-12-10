import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.57.0';
import { clientIp } from './ip.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { ...corsHeaders, 'Content-Type': 'application/json' },
});

const normalizePhone = (value: string) => {
  let digits = value.replace(/[^0-9]/g, '');
  if (digits.startsWith('00')) digits = digits.slice(2);
  // Sudan local format: 0XXXXXXXXX -> 249XXXXXXXXX.
  if (digits.startsWith('0') && digits.length === 10) digits = `249${digits.slice(1)}`;
  else if (digits.length === 9 && digits.startsWith('9')) digits = `249${digits}`;
  if (digits.length < 8 || digits.length > 15) throw new Error('رقم الهاتف غير صالح');
  return `+${digits}`;
};

const toHex = (buffer: ArrayBuffer) =>
  Array.from(new Uint8Array(buffer)).map((b) => b.toString(16).padStart(2, '0')).join('');

const hashOtp = async (code: string, secret: string) => {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(code));
  return toHex(signature);
};

// Temporary compatibility path for challenges issued before the HMAC change.
// Remove once all pre-migration codes (max 5 minutes) have expired.
const legacyHashOtp = async (code: string, secret: string) => {
  const data = new TextEncoder().encode(`${secret}:${code}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return toHex(digest);
};

const randomOtp = () => {
  const bytes = new Uint32Array(1);
  crypto.getRandomValues(bytes);
  return String(100000 + (bytes[0] % 900000));
};

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { autoRefreshToken: false, persistSession: false } },
);

async function logLogin(userId: string | null, phoneE164: string, success: boolean) {
  const result = await admin.from('login_events').insert({
    user_id: userId,
    phone_e164: phoneE164,
    method: 'whatsapp_otp',
    success,
  });
  if (result.error) console.error('Login audit insert failed', result.error);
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
    console.error('WhatsApp send failed', await response.text());
    throw new Error('تعذر إرسال رمز التحقق عبر WhatsApp');
  }
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  try {
    const { action, phone, code } = await req.json();
    const phoneE164 = normalizePhone(String(phone ?? ''));
    const secret = Deno.env.get('PHONE_OTP_SECRET');
    if (!secret) return json({ error: 'OTP service is not configured' }, 503);

    if (action === 'send') {
      const sourceIp = clientIp(req.headers);
      const ipKey = await hashOtp(sourceIp, secret);
      const quota = await admin.rpc('consume_otp_ip_quota', {
        p_key_hash: ipKey,
        p_window_seconds: 3600,
        p_max_requests: 10,
      });
      if (quota.error) throw quota.error;
      if (quota.data !== true) return json({ error: 'تم تجاوز عدد طلبات التحقق. حاول لاحقاً' }, 429);

      const recent = await admin.from('phone_otp_challenges')
        .select('id,last_sent_at')
        .eq('phone_e164', phoneE164)
        .is('consumed_at', null)
        .gt('expires_at', new Date().toISOString())
        .order('created_at', { ascending: false })
        .limit(1);
      if (recent.error) throw recent.error;
      if (recent.data?.[0]) {
        const elapsed = Date.now() - new Date(recent.data[0].last_sent_at).getTime();
        if (elapsed < 60_000) return json({ error: 'انتظر دقيقة قبل طلب رمز جديد' }, 429);
      }

      // Cap the number of codes sent to a single phone number, independently
      // of the source IP, so rotating IPs cannot flood one victim.
      const phoneKey = await hashOtp(`phone:${phoneE164}`, secret);
      const phoneQuota = await admin.rpc('consume_otp_ip_quota', {
        p_key_hash: phoneKey,
        p_window_seconds: 3600,
        p_max_requests: 5,
      });
      if (phoneQuota.error) throw phoneQuota.error;
      if (phoneQuota.data !== true) {
        return json({ error: 'تم تجاوز عدد الرموز المسموح لهذا الرقم. حاول لاحقاً' }, 429);
      }

      const codeValue = randomOtp();
      const codeHash = await hashOtp(codeValue, secret);
      const now = new Date();
      const expires = new Date(now.getTime() + 5 * 60_000);

      const cancelled = await admin.from('phone_otp_challenges')
        .update({ consumed_at: now.toISOString() })
        .eq('phone_e164', phoneE164)
        .is('consumed_at', null);
      if (cancelled.error) throw cancelled.error;

      const inserted = await admin.from('phone_otp_challenges').insert({
        phone_e164: phoneE164,
        code_hash: codeHash,
        purpose: 'login',
        expires_at: expires.toISOString(),
        last_sent_at: now.toISOString(),
      });
      if (inserted.error) throw inserted.error;

      await sendWhatsAppOtp(phoneE164, codeValue);
      return json({ ok: true, expiresInSeconds: 300, resendAfterSeconds: 60 });
    }

    if (action === 'verify') {
      const expected = await hashOtp(String(code ?? ''), secret);
      const legacyExpected = await legacyHashOtp(String(code ?? ''), secret);
      const verification = await admin.rpc('verify_otp_challenge', {
        p_phone: phoneE164,
        p_code_hash: expected,
        p_legacy_code_hash: legacyExpected,
      });
      if (verification.error) throw verification.error;

      const status = (verification.data as { status?: string } | null)?.status;
      if (status !== 'ok') {
        await logLogin(null, phoneE164, false);
        if (status === 'too_many_attempts') return json({ error: 'تم تجاوز عدد المحاولات' }, 429);
        if (status === 'expired') return json({ error: 'انتهت صلاحية الرمز' }, 400);
        if (status === 'not_found') return json({ error: 'لا يوجد رمز فعال' }, 400);
        return json({ error: 'رمز التحقق غير صحيح' }, 400);
      }

      const lookup = await admin.rpc('find_auth_user_by_phone', { p_phone: phoneE164 });
      if (lookup.error) throw lookup.error;
      const existingId = lookup.data as string | null;
      const temporaryPassword = `${crypto.randomUUID()}-${crypto.randomUUID()}`;
      let userId = existingId;

      if (!existingId) {
        const created = await admin.auth.admin.createUser({ phone: phoneE164, password: temporaryPassword, phone_confirm: true });
        if (created.error) throw created.error;
        userId = created.data.user.id;
      } else {
        const updated = await admin.auth.admin.updateUserById(existingId, { password: temporaryPassword, phone_confirm: true });
        if (updated.error) throw updated.error;
      }

      const profile = await admin.from('profiles').upsert({ id: userId, phone: phoneE164, phone_verified: true }, { onConflict: 'id' });
      if (profile.error) throw profile.error;

      const tokenResponse = await fetch(`${Deno.env.get('SUPABASE_URL')}/auth/v1/token?grant_type=password`, {
        method: 'POST',
        headers: { apikey: Deno.env.get('SUPABASE_ANON_KEY')!, 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone: phoneE164, password: temporaryPassword }),
      });
      const session = await tokenResponse.json();
      if (!tokenResponse.ok || !session.access_token || !session.refresh_token) {
        console.error('Token exchange failed', session);
        await logLogin(userId, phoneE164, false);
        return json({ error: 'تم التحقق من الهاتف لكن تعذر إنشاء جلسة الدخول' }, 500);
      }
      await logLogin(userId, phoneE164, true);
      return json({ ok: true, accessToken: session.access_token, refreshToken: session.refresh_token });
    }

    return json({ error: 'إجراء غير معروف' }, 400);
  } catch (error) {
    console.error(error);
    const safeMessages = new Set([
      'رقم الهاتف غير صالح',
      'تعذر إرسال رمز التحقق عبر WhatsApp',
    ]);
    const message = error instanceof Error && safeMessages.has(error.message)
      ? error.message
      : 'حدث خطأ غير متوقع. حاول لاحقاً';
    return json({ error: message }, 500);
  }
});
