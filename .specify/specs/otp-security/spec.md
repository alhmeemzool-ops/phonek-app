# Phone OTP abuse-resistance specification

## Problem
The existing OTP endpoint accepted unbounded request bodies, returned broad server errors, trusted a caller-controlled forwarding header for its IP quota, and performed challenge attempt reads and writes as separate operations. Concurrent verification requests could race the attempt counter and reuse a valid challenge.

## Desired outcome
OTP sends and verification attempts are bounded by atomic server-side quotas. A challenge can be consumed at most once, even when requests race. Malformed requests are rejected before database work. Browser calls are allowed only from explicitly configured PhoneK origins; native requests without an Origin header remain supported.

## Users and trust boundaries
- Unauthenticated PhoneK client (Android or browser).
- Supabase Edge Function.
- Supabase Postgres tables and service-role-only RPCs.
- WhatsApp Business API provider.
- Cloudflare-provided client IP header, when present.

## Functional requirements
1. Accept POST JSON only; reject other methods, content types, malformed JSON and bodies above 4 KiB.
2. Accept only send and verify actions, a bounded string phone value and a six-digit OTP (Arabic-Indic and Persian digits are normalized).
3. Generate OTPs using a cryptographically secure random source without modulo bias.
4. Limit sends by trusted Cloudflare client IP when available, per phone per hour and one resend per phone per 60 seconds.
5. Limit verification by trusted Cloudflare client IP when available and per phone per hour.
6. Bound provider calls and token exchange with timeouts.
7. Never log OTP values, provider response bodies, access tokens or refresh tokens.
8. Enforce exact browser-origin allowlisting through PHONEK_ALLOWED_ORIGINS. Native requests without Origin remain supported.
9. Increment attempts and consume a valid OTP in one database transaction. A challenge must not be reusable after success or lockout.

## Security requirements
- All quota keys are keyed hashes; raw phone numbers and IP addresses are not stored in the quota table.
- OTP tables and RPCs remain inaccessible to anon and authenticated roles.
- Only service_role may call quota and verification RPCs.
- A caller cannot select a challenge belonging to another phone because the function queries by normalized phone and the challenge ID is obtained server-side.
- Failed verification must not expose account existence.

## Acceptance tests
- First quota call allowed; next call at the limit denied; quota resets after window expiry.
- Twenty-four concurrent requests with a quota of five produce exactly five allowed calls.
- Wrong attempts count atomically; final miss locks and consumes the challenge.
- Correct OTP verifies once; a second concurrent or later use is rejected.
- anon cannot read OTP challenges or execute service-only RPCs.
- Invalid content type, malformed JSON, oversized body, invalid action, invalid phone and malformed code are rejected.
- Unlisted browser origins are rejected; an allowlisted browser origin receives CORS headers; native requests without Origin continue.

## Rollout and rollback
Apply the timestamped migration after the historical OTP schema, set PHONEK_ALLOWED_ORIGINS to exact production/preview web origins, deploy the updated phone-otp Edge Function, then test send/verify from Android and allowed web origins. Do not deploy while the linked project is inactive. Roll back the function and migration only with a reviewed compatibility plan; do not rewrite migration history.
