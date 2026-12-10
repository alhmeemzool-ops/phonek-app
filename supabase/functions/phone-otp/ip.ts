/**
 * Returns the client address used for OTP rate limiting.
 *
 * A caller can send its own x-forwarded-for value, so the first entry is not
 * trusted. Cloudflare's cf-connecting-ip is authoritative when present;
 * otherwise use the last proxy-appended x-forwarded-for entry.
 */
export function clientIp(headers: Headers): string {
  const cf = headers.get('cf-connecting-ip')?.trim();
  if (cf) return cf;

  const real = headers.get('x-real-ip')?.trim();
  if (real) return real;

  const forwarded = headers.get('x-forwarded-for');
  if (forwarded) {
    const parts = forwarded
      .split(',')
      .map((part) => part.trim())
      .filter((part) => part.length > 0);
    if (parts.length > 0) return parts[parts.length - 1];
  }

  return 'unknown';
}
