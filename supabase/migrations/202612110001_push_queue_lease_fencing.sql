-- Fence stale push workers: every claim receives a fresh lease token.
alter table private.push_notification_outbox
  add column if not exists lease_token uuid;

create or replace function public.claim_push_notification_jobs_v2(p_limit integer default 25)
returns table (
  id uuid,
  message_id uuid,
  thread_id uuid,
  sender_id uuid,
  recipient_id uuid,
  push_token_id uuid,
  attempt_count integer,
  lease_token uuid
)
language sql
security definer
set search_path = ''
as $$
  with picked as (
    select q.id
    from private.push_notification_outbox q
    where (q.status = 'pending' and q.available_at <= clock_timestamp())
       or (q.status = 'processing' and q.locked_until <= clock_timestamp())
    order by q.available_at, q.created_at
    for update skip locked
    limit greatest(1, least(coalesce(p_limit, 25), 100))
  )
  update private.push_notification_outbox q
  set status = 'processing',
      attempt_count = q.attempt_count + 1,
      locked_until = clock_timestamp() + interval '2 minutes',
      lease_token = gen_random_uuid(),
      last_error_code = null
  from picked
  where q.id = picked.id
  returning q.id, q.message_id, q.thread_id, q.sender_id, q.recipient_id,
            q.push_token_id, q.attempt_count, q.lease_token;
$$;

create or replace function public.complete_push_notification_job_v2(
  p_job_id uuid,
  p_lease_token uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rows integer := 0;
begin
  update private.push_notification_outbox
  set status = 'sent', sent_at = clock_timestamp(),
      locked_until = null, lease_token = null, last_error_code = null
  where id = p_job_id and status = 'processing'
    and lease_token = p_lease_token;
  get diagnostics v_rows = row_count;
  return v_rows > 0;
end;
$$;

create or replace function public.fail_push_notification_job_v2(
  p_job_id uuid,
  p_lease_token uuid,
  p_error_code text,
  p_retryable boolean default true
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  update private.push_notification_outbox
  set status = case
        when not coalesce(p_retryable, false) or attempt_count >= 5 then 'failed'
        else 'pending'
      end,
      available_at = case
        when not coalesce(p_retryable, false) or attempt_count >= 5 then available_at
        else clock_timestamp() + make_interval(
          secs => least(3600, (15 * power(2, greatest(attempt_count - 1, 0)))::integer)
        )
      end,
      locked_until = null,
      lease_token = null,
      last_error_code = left(coalesce(nullif(p_error_code, ''), 'unknown'), 80)
  where id = p_job_id and status = 'processing'
    and lease_token = p_lease_token
  returning status into v_status;
  return coalesce(v_status, 'not_claimed');
end;
$$;

revoke all on function public.claim_push_notification_jobs_v2(integer) from public, anon, authenticated;
revoke all on function public.complete_push_notification_job_v2(uuid, uuid) from public, anon, authenticated;
revoke all on function public.fail_push_notification_job_v2(uuid, uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.claim_push_notification_jobs_v2(integer) to service_role;
grant execute on function public.complete_push_notification_job_v2(uuid, uuid) to service_role;
grant execute on function public.fail_push_notification_job_v2(uuid, uuid, text, boolean) to service_role;

-- Disable the unfenced worker RPCs so new workers cannot accidentally use them.
revoke execute on function public.claim_push_notification_jobs(integer) from service_role;
revoke execute on function public.complete_push_notification_job(uuid) from service_role;
revoke execute on function public.fail_push_notification_job(uuid, text, boolean) from service_role;
