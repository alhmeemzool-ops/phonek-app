# OTP hardening implementation plan

## Repository facts verified
- OTP challenge and quota tables are created by supabase/migrations/004_phone_otp.sql.
- The existing OTP Edge Function uses the service-role client and WhatsApp provider.
- The quota RPC was previously implemented with SELECT FOR UPDATE followed by INSERT/UPDATE, which does not safely serialize the first insert for a new key.
- Challenge attempts were previously read and incremented in separate requests, allowing races.
- Supabase project status is inactive; live migration and Edge Function deployment are blocked.

## Design
Replace quota mutation with a single INSERT ... ON CONFLICT DO UPDATE operation. Add a service-role-only verification RPC that increments attempts and consumes a valid/locked challenge in one update. Validate HTTP input before any privileged database call. Use only the Cloudflare-provided client-IP header for IP quotas; per-phone quotas remain mandatory when no trusted IP header is present.

## Changes by layer
- Edge Function: request validation, OTP normalization, quota calls, atomic verification RPC, CORS allowlist, bounded provider calls and redacted logs.
- Postgres: new uniquely named migration, service-role-only RPCs.
- Tests: disposable PostgreSQL fixture, behavior tests and 24-way concurrent quota test.
- Documentation: specification, acceptance criteria, required PHONEK_ALLOWED_ORIGINS setting and rollout sequence.

## Compatibility checks
No Flutter package, Android application ID, signing file, release version, update manifest or Quick APK workflow changes.

## Validation plan
Deno type-check all Edge Functions. Apply historical OTP schema and new migration to a disposable PostgreSQL 17 database. Run replay, lockout, privilege, window-reset and concurrency tests. Then run Flutter tests and device/browser smoke tests. Live staging validation remains a separate gate.

## Risks and rollback
Browser OTP requests require PHONEK_ALLOWED_ORIGINS to be set before deploying this function. Native requests without Origin are unaffected. Keep the previous function deployable for rollback; do not remove or rename the historical OTP migration.
