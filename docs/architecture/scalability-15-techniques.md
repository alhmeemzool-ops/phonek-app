# PhoneK scalability architecture — 15 techniques

**Status:** staged implementation. Phase-1 SQL changes are committed and covered by disposable PostgreSQL CI fixture tests; they are not applied to the linked Supabase project and have not been live-runtime-tested. No production infrastructure is claimed as provisioned.

## Non-negotiable compatibility constraints

- Keep Android application ID/package: `com.phonek.phonek_app`.
- Keep the existing release signing configuration and private keystore out of Git.
- Keep Quick APK and Full Release workflows separate.
- Keep the incremental APK updater's SHA-256 verification, patch-base verification, and fallback behavior unchanged.
- Do not edit `pubspec.yaml`, `update.json`, release tags, or production secrets as part of backend scaling work.
- Do not split the existing application into microservices merely to satisfy a checklist.

## Current repository facts verified on 2026-12-10

- Flutter app using Supabase Auth, Postgres, Storage, Realtime and Edge Functions; Firebase Cloud Messaging is used for push notifications.
- Existing image bucket and private chat voice bucket are in use.
- Existing `send-push-notification` Edge Function performs synchronous FCM sends after validating the caller and chat message.
- Existing migrations include duplicate historical numeric prefixes; new migrations must use unique timestamped names and must not rename old migrations.
- Existing app has a cached-network-image dependency.
- Main branch currently has a version mismatch: `pubspec.yaml` says `1.0.96+96`, while `update.json` advertises version code 103. Do not build or publish a release until this is reconciled in a dedicated release-safe change.
- Supabase project linked to this account is currently **INACTIVE**. No production SQL, Edge Function deployment, or live verification can be performed until the project is active.

## Implementation map

| # | Technique | Current implementation state |
|---|---|---|
| 01 Load balancing | Not provisioned; managed Supabase ingress/replica load balancer depends on active project and plan. |
| 02 CDN | Public immutable listing/accessory image uploads now set a one-year cache-control lifetime; Supabase custom CDN domain/origin policy and cache-hit verification remain pending. |
| 03 Caching | Existing Flutter image caching and local recent-listing offline cache are present; unique public image objects now receive long-lived cache headers. Shared API TTL caching and invalidation are not implemented. |
| 04 Rate limiting | **Code + SQL + CI tests authored:** atomic 30/hour seller-contact cap, shared 60/minute authenticated push-dispatch cap, and OTP per-phone send/verify quotas plus optional per-IP quotas only behind a verified Cloudflare proxy with concurrency-safe Postgres counters. Not deployed to the inactive project. |
| 05 Horizontal scaling | Push function now caps concurrent FCM requests at five per batch; platform-level scaling and load testing remain pending. |
| 06 Indexing | **SQL migration authored:** query-pattern indexes for active listings, seller listings, chat threads/messages, listing events, and enabled push tokens. Not deployed or query-plan-tested. |
| 07 Replication | Not provisioned; no read replica or stale-read routing. |
| 08 Sharding | Not implemented; no workload evidence justifies it yet. |
| 09 Consistent hashing | Not implemented; no custom distributed cache/shard router exists. |
| 10 Eventual consistency | **Consistency boundaries documented:** authorization, ownership, offers/swaps, OTP consumption, and chat writes remain strongly consistent; notification delivery, analytics, derived counters, and public catalog cache may converge asynchronously. Reconciliation/lag alerts remain pending. |
| 11 Message queues | **Code authored:** per-device Postgres outbox, insert trigger, SKIP LOCKED claim RPC, bounded Edge worker, exponential retry, failed/dead-letter state, and bounded 30-day terminal-job retention. Not deployed or scheduled. See `push-queue-runbook.md`. |
| 12 Idempotency | **Partial:** unique `(message_id, push_token_id)` prevents duplicate outbox jobs and sent device jobs are not re-claimed. Delivery remains at-least-once if FCM succeeds but DB acknowledgement is lost; request-level idempotency for other critical mutations is still pending. |
| 13 Microservices | Deliberately remains a modular monolith; no extraction justified. |
| 14 Circuit breakers | **Code authored:** persistent FCM closed/open/half-open state in Postgres, five-failure trip threshold, two-minute cooldown, single leased half-open probe, and worker-side gate. Requires deployment and outage testing. |
| 15 Observability | Push delivery now emits structured, redacted completion/failure logs with request ID and latency. Dashboards, traces, alerts, and end-to-end redaction checks remain pending. |

### Phase-1 SQL change authored

File: `supabase/migrations/202612100002_scalability_foundation.sql`

- Adds composite/partial indexes matching query shapes verified in `lib/data/app_state.dart`, `lib/screens/admin_operations_monitor_screen.dart`, and the push function.
- Replaces `public.get_seller_contact(uuid)` with the same authenticated-only result shape plus an atomic per-account limit of 30 lookups per hour. The counter is global per account, rather than per seller, to make bulk scraping harder.
- Adds `public.consume_api_rate_limit(uuid,text,integer,integer)`, a service-role-only atomic shared limiter for authenticated Edge Function actions; push dispatch is capped at 60 requests per actor per minute and has behavior/permission assertions in CI.
- Adds bounded JSON payload parsing and UUID validation to push dispatch; malformed, oversized, or non-object bodies are rejected before privileged database lookups.
- Hardens `send-push-notification`: validates the caller and acknowledges the durable outbox instead of sending synchronously.
- Adds a persistent FCM circuit breaker shared across Edge Function isolates; five transient provider failures open it for two minutes, then one half-open worker probe tests recovery.
- Adds `process-push-notification-queue`: per-device worker, max-five concurrent sends, batches capped at ten jobs per scheduled invocation, bounded provider timeouts/retries, invalid-token deactivation, retry backoff, and structured logs without token/message-body logging.
- Adds `202612100003_push_notification_outbox.sql`: atomic enqueue trigger, unique per-message/per-device job key, SKIP LOCKED claims, service-role-only worker RPCs, retry limit and terminal failed state.
- Adds `docs/architecture/push-queue-runbook.md` with Vault/pg_cron schedule, staging deployment order and queue monitoring queries. The schedule is not installed.
- Public listing/accessory image uploads use immutable timestamped paths and a one-year `cacheControl` value; private chat voice media is unchanged.
- Adds only new objects/indexes and replaces one existing RPC; it does not rename historical migrations or touch Android release/signing/update files.
- **Not applied:** the linked Supabase project is inactive. The migration still needs staging execution, query-plan review, concurrency testing, and Supabase security/performance advisor review before production.


| # | Technique | PhoneK implementation target | Acceptance evidence |
|---|---|---|---|
| 01 | Load balancing | Managed edge ingress in front of stateless API/Edge Function workloads; health checks and failover. Supabase-managed ingress is not self-configurable by this app repository. | Provider configuration, health-check/failover test, measured traffic distribution. |
| 02 | CDN | Serve public listing images and static assets through a CDN/custom domain with immutable versioned URLs; keep private chat media behind authenticated Storage access. | Cache headers, origin protection, cache-hit metrics, private-object access tests. |
| 03 | Caching | Keep Flutter image cache; add bounded TTL caching only for public catalog/reference reads. Never cache seller contact, auth/session, admin, or private chat data in a shared cache. | Cache invalidation tests and reduced origin reads; privacy tests. |
| 04 | Rate limiting | Enforce server-side limits for OTP, seller-contact RPC, listing writes, chat/push triggers and other costly endpoints; key by authenticated user and IP/device where available. | Concurrent limit tests, 429 responses, bypass tests. |
| 05 | Horizontal scaling | Keep Edge Functions stateless; move durable state to Postgres/Storage and use provider-managed concurrency/compute scaling. | Load test with increasing concurrency and stable latency/error rate. |
| 06 | Indexing | Add workload-driven composite/partial indexes for listings, chat threads/messages, favorites, seller lookup and event tables only after checking query plans and existing indexes. | `EXPLAIN (ANALYZE, BUFFERS)` before/after and index-size review. |
| 07 | Replication | Use managed Postgres read replicas for read-heavy workloads when plan/region supports them; route only stale-tolerant reads to replicas. Keep writes and authorization-sensitive reads on primary. | Replica lag dashboard, read routing test, failover/restore runbook. |
| 08 | Sharding | Not a first deployment step. Define a future partition/shard key (likely tenant/user or time for append-only events) only after measured primary-database limits. | Benchmark proving single primary/partitioning is insufficient; migration and cross-shard query design. |
| 09 | Consistent hashing | Only needed if PhoneK operates its own distributed cache or shard router. Prefer managed cache routing initially. | Deterministic key-placement tests and node-add/remove rebalance tests. |
| 10 | Eventual consistency | Explicitly permit it only for derived counters, analytics, search projections, and notification status. Keep listings ownership, contact privacy, offers, and transactional state strongly consistent. | Documented consistency contract and reconciliation tests. |
| 11 | Message queues | Replace synchronous notification fan-out with a durable outbox/queue and retrying worker; deduplicate jobs and dead-letter repeated failures. | Retry, duplicate-delivery, poison-message, and backlog-drain tests. |
| 12 | Idempotency | Add request idempotency keys to payment/offer/swap/critical mutations and notification enqueue operations; enforce uniqueness in Postgres. | Same key/same payload returns same result; conflicting payload is rejected. |
| 13 | Microservices | Retain a modular monolith plus stateless Edge Functions. Extract a service only when ownership, independent scaling, or deployment cadence justifies its operational cost. | Service boundary, owner, SLO, data contract and independent deployment tests before extraction. |
| 14 | Circuit breakers | Add bounded timeouts, retry budgets and circuit breaking around FCM, maps/geocoding and other external providers; never retry non-idempotent mutations blindly. | Simulated provider outage, open/half-open/closed state tests. |
| 15 | Observability | Structured request IDs, sanitized logs, error reporting, DB slow-query monitoring, Edge Function latency, queue depth, cache hit ratio and alerts. Never log OTPs, tokens, private phone numbers or message bodies. | Dashboard, alert delivery test, trace correlation and redaction tests. |


## Consistency contract (technique 10)

PhoneK must not trade authorization or transactional correctness for availability. The following data remains strongly consistent on the primary Postgres database:

- Listing ownership, moderation state, price and availability changes.
- Offer/swap acceptance, rejection, and state transitions.
- Seller-contact privacy and account/role authorization.
- OTP challenge consumption and attempt counters.
- Chat message creation and its notification-outbox enqueue trigger (same database transaction).

The following may be eventually consistent because they are derived or delivery-oriented:

- FCM notification delivery state and device delivery retries.
- Public catalog cache entries and CDN copies of immutable, versioned images.
- Analytics, activity aggregates, and non-authoritative dashboard counters.

Rules: never serve a cached seller phone number, private chat content, admin data, auth/session state, or a pending offer/swap decision from a shared cache. Every cached public object must have a bounded lifetime or immutable versioned URL. Queue status is operational telemetry, not proof that a notification was displayed on a device. Reconciliation must compare source records with derived counts and queue terminal states; unresolved lag and dead-letter growth require alerts before production rollout.

## Safe rollout sequence

1. Baseline: capture schema, current indexes, RLS, query plans, Edge Function configuration, traffic and error metrics.
2. Low-risk foundations: observability, query/index tuning, bounded public-data caching, rate limits, idempotency.
3. Async workloads: durable outbox/queue, worker retries, notification deduplication, circuit breakers.
4. Delivery and read scaling: CDN for public media, managed replicas and explicit stale-read routing.
5. Capacity expansion: provider-managed horizontal scaling/load balancing.
6. Only after load-test evidence: partitioning/sharding and any custom consistent-hash routing.
7. Microservice extraction only with an independently justified service boundary.

## Deployment gates

- Activate and verify the linked Supabase project before applying migrations or deploying Edge Functions. Reactivation may incur charges and requires owner approval.
- Inspect live schema and migration history first; do not assume repository migrations exactly match production.
- Use a Supabase development branch or staging project for DDL and function validation.
- Run Supabase security/performance/health issue checks after each database change.
- Run Flutter analyze/tests and the existing device matrix before merging.
- Never publish a release APK from this architecture branch; release/version changes are separate.
- Do not mark a technique complete based on a document or a configuration placeholder. Completion requires deployed configuration plus a reproducible verification result.

## Explicitly not done yet

No CDN, load balancer, read replica, sharding topology, distributed cache, or production observability service has been provisioned. The two scalability migrations and push queue worker are committed but unexecuted/undeployed. The push worker cron schedule is not installed. Public-image cache headers are in app code but are not built/released yet. All production changes remain blocked while the linked Supabase project is inactive; reactivation must be approved because it may restart billing.
