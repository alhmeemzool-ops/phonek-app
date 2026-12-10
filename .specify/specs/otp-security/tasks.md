# OTP hardening tasks

- [x] Inspect existing OTP schema and Edge Function.
- [x] Add atomic quota upsert and service-only verification RPC.
- [x] Validate method, content type, body size, action, phone and OTP format.
- [x] Add per-phone send/verify quotas and resend cooldown.
- [x] Add exact browser-origin allowlist and bounded provider calls.
- [x] Add isolated PostgreSQL behavior and concurrency tests.
- [x] Document required environment configuration and rollout sequence.
- [ ] Run GitHub Deno type-check workflow.
- [ ] Run PostgreSQL 17 OTP behavior and concurrency workflow.
- [ ] Configure PHONEK_ALLOWED_ORIGINS in active Supabase project.
- [ ] Deploy migration and Edge Function to staging.
- [ ] Test Android and allowed browser send/verify, replay and lockout.
- [ ] Review Supabase Security/Performance Advisors before production.
