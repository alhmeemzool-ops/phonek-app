# PhoneK push notification queue runbook

## What changed

1. A database trigger runs after each new `chat_messages` row.
2. It creates one private outbox job for every currently enabled FCM device belonging to the other chat participant.
3. The app-facing `send-push-notification` Edge Function still validates the JWT, thread membership, and message sender. It now acknowledges the durable outbox job instead of sending to FCM inline.
4. `process-push-notification-queue` claims up to 10 jobs using `FOR UPDATE SKIP LOCKED`, processes at most five FCM sends concurrently, and records success or retry state.
5. Retryable failures are retried with exponential backoff; jobs stop after five attempts. Non-retryable/invalid-device jobs become `failed` and can be inspected as dead letters.

Jobs are per device, so a device that has already succeeded is not re-queued merely because another device failed. Delivery is **at least once**, not mathematically exactly once: if FCM accepts a message but the worker loses its database acknowledgement, a retry can still duplicate that device notification.

## Deployment order (staging first)

Do not deploy only one part of this change. The trigger, dispatcher, worker, and schedule are one coordinated release.

1. Confirm the target Supabase project is active and create/verify a staging environment.
2. Inspect live migration history and schema. The repo contains historical duplicate numeric migration prefixes; never rename old migrations.
3. Apply pending migrations, including:
   - `202612100002_scalability_foundation.sql`
   - `202612100003_push_notification_outbox.sql`
4. Deploy both Edge Functions:
   - `send-push-notification`
   - `process-push-notification-queue`
5. Verify `process-push-notification-queue` has JWT verification enabled. Its caller must present the service-role JWT; never put that key in the Flutter app.
6. Confirm the existing Firebase secrets are set for Edge Functions:
   - `FIREBASE_PROJECT_ID`
   - `FIREBASE_CLIENT_EMAIL`
   - `FIREBASE_PRIVATE_KEY`
7. Configure the scheduled worker below. Until the schedule is active, messages will be queued but not delivered by the worker.
8. Run the staging checks and send messages to accounts with one and multiple FCM devices. Confirm sent, retry, invalid-token, and failed states.
9. Only after staging passes, apply the same coordinated deployment to production.

## Schedule the worker every minute

The linked project must have the Supabase Vault, `pg_cron`, and `pg_net` features available. In the Supabase SQL Editor, enable the scheduler and HTTP extension if they are not already enabled:

```sql
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
```

Then store the project URL and service-role key in Vault. Replace the placeholders locally in the SQL editor; do not commit the actual values or send them in chat.

```sql
select vault.create_secret(
  'https://YOUR_PROJECT_REF.supabase.co',
  'phonek_project_url'
);

select vault.create_secret(
  'YOUR_SERVICE_ROLE_JWT',
  'phonek_worker_service_role_key'
);
```

Then schedule the function:

```sql
select cron.schedule(
  'phonek-push-notification-worker',
  '* * * * *',
  $job$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'phonek_project_url'
    ) || '/functions/v1/process-push-notification-queue',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'phonek_worker_service_role_key'
      ),
      'apikey', (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'phonek_worker_service_role_key'
      )
    ),
    body := jsonb_build_object('source', 'cron'),
    timeout_milliseconds := 90000
  );
  $job$
);
```

Check the result of `cron.schedule`; then verify that the job appears:

```sql
select jobid, jobname, schedule, active
from cron.job
where jobname = 'phonek-push-notification-worker';
```

## Retain terminal jobs

Sent and terminally failed jobs are retained for 30 days by default. The cleanup RPC clamps the requested retention period to 7–180 days. Schedule it daily after the worker schedule is active:

```sql
select cron.schedule(
  'phonek-push-outbox-retention',
  '17 3 * * *',
  $ select public.purge_push_notification_jobs(30); $
);
```

This removes only `sent` and `failed` jobs; pending and processing jobs are never purged by this function.

## FCM circuit breaker

The worker checks a Postgres-backed circuit before claiming jobs. Five transient FCM/OAuth failures open the circuit for two minutes; after the cooldown, one worker receives a 30-second half-open probe lease. A successful provider response closes the circuit. Invalid device tokens do not count as provider outages.

Inspect circuit state:

```sql
select provider, state, failure_count, opened_until,
       probe_locked_until, last_error_code, updated_at
from private.provider_circuit_breakers;
```

Do not manually force the circuit closed during a real provider outage. First verify Firebase project credentials and FCM availability.

## Monitoring

Queue state:

```sql
select status, count(*) as jobs
from private.push_notification_outbox
group by status
order by status;
```

Oldest pending jobs:

```sql
select id, message_id, recipient_id, attempt_count, available_at, last_error_code
from private.push_notification_outbox
where status in ('pending', 'processing')
order by created_at
limit 50;
```

Recent cron executions:

```sql
select start_time, end_time, status, return_message
from cron.job_run_details
where jobid = (
  select jobid from cron.job
  where jobname = 'phonek-push-notification-worker'
)
order by start_time desc
limit 20;
```

To pause or remove the schedule:

```sql
select cron.unschedule('phonek-push-notification-worker');
```

Do not delete failed jobs until their error codes have been reviewed. Do not expose the private outbox table through the Supabase Data API or grant access to `anon`/ `authenticated`.

## Important status

The repository code and SQL are prepared on the architecture branch. The linked Supabase project is currently inactive, so this queue is not deployed, scheduled, or delivering production notifications yet. Reactivating the project may restart billing and requires the owner's approval.
