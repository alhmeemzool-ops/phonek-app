-- PhoneK durable push notification outbox.
-- A message insert atomically creates one job per currently-enabled recipient device.
-- Workers claim jobs with SKIP LOCKED; transient failures are retried with backoff.

create table if not exists private.push_notification_outbox (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.chat_messages(id) on delete cascade,
  thread_id uuid not null references public.chat_threads(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  push_token_id uuid not null references public.push_tokens(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'processing', 'sent', 'failed')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  available_at timestamptz not null default now(),
  locked_until timestamptz,
  last_error_code text,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (message_id, push_token_id)
);

create index if not exists push_outbox_ready_idx
  on private.push_notification_outbox (available_at, created_at)
  where status = 'pending';

create index if not exists push_outbox_expired_lease_idx
  on private.push_notification_outbox (locked_until)
  where status = 'processing';

revoke all on table private.push_notification_outbox from public, anon, authenticated;

create or replace function private.enqueue_chat_push_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient_id uuid;
begin
  select case
    when t.buyer_id = new.sender_id then t.seller_id
    when t.seller_id = new.sender_id then t.buyer_id
    else null
  end
  into v_recipient_id
  from public.chat_threads t
  where t.id = new.thread_id;

  if v_recipient_id is null then
    return new;
  end if;

  insert into private.push_notification_outbox (
    message_id, thread_id, sender_id, recipient_id, push_token_id
  )
  select
    new.id, new.thread_id, new.sender_id, v_recipient_id, pt.id
  from public.push_tokens pt
  where pt.user_id = v_recipient_id
    and pt.enabled = true
  on conflict (message_id, push_token_id) do nothing;

  return new;
end;
$$;

revoke all on function private.enqueue_chat_push_notification() from public, anon, authenticated;

drop trigger if exists trg_enqueue_chat_push_notification on public.chat_messages;
create trigger trg_enqueue_chat_push_notification
after insert on public.chat_messages
for each row execute function private.enqueue_chat_push_notification();

create or replace function public.claim_push_notification_jobs(p_limit integer default 25)
returns table (
  id uuid,
  message_id uuid,
  thread_id uuid,
  sender_id uuid,
  recipient_id uuid,
  push_token_id uuid,
  attempt_count integer
)
language sql
security definer
set search_path = ''
as $$
  with picked as (
    select q.id
    from private.push_notification_outbox q
    where (
      q.status = 'pending'
      and q.available_at <= clock_timestamp()
    ) or (
      q.status = 'processing'
      and q.locked_until <= clock_timestamp()
    )
    order by q.available_at, q.created_at
    for update skip locked
    limit greatest(1, least(coalesce(p_limit, 25), 100))
  )
  update private.push_notification_outbox q
  set status = 'processing',
      attempt_count = q.attempt_count + 1,
      locked_until = clock_timestamp() + interval '2 minutes',
      last_error_code = null
  from picked
  where q.id = picked.id
  returning q.id, q.message_id, q.thread_id, q.sender_id, q.recipient_id,
            q.push_token_id, q.attempt_count;
$$;

create or replace function public.complete_push_notification_job(p_job_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rows integer := 0;
begin
  update private.push_notification_outbox
  set status = 'sent',
      sent_at = clock_timestamp(),
      locked_until = null,
      last_error_code = null
  where id = p_job_id
    and status = 'processing';
  get diagnostics v_rows = row_count;
  return v_rows > 0;
end;
$$;

create or replace function public.fail_push_notification_job(
  p_job_id uuid,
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
      last_error_code = left(coalesce(nullif(p_error_code, ''), 'unknown'), 80)
  where id = p_job_id
    and status = 'processing'
  returning status into v_status;

  return coalesce(v_status, 'not_claimed');
end;
$$;

revoke all on function public.claim_push_notification_jobs(integer) from public, anon, authenticated;
revoke all on function public.complete_push_notification_job(uuid) from public, anon, authenticated;
revoke all on function public.fail_push_notification_job(uuid, text, boolean) from public, anon, authenticated;

grant execute on function public.claim_push_notification_jobs(integer) to service_role;
grant execute on function public.complete_push_notification_job(uuid) to service_role;
grant execute on function public.fail_push_notification_job(uuid, text, boolean) to service_role;

comment on table private.push_notification_outbox is
  'Durable per-device FCM jobs. Only service-role worker RPCs can claim or update jobs.';


create index if not exists push_outbox_terminal_retention_idx
  on private.push_notification_outbox (created_at)
  where status in ('sent', 'failed');

create or replace function public.purge_push_notification_jobs(p_retention_days integer default 30)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted bigint := 0;
  v_days integer := greatest(7, least(coalesce(p_retention_days, 30), 180));
begin
  delete from private.push_notification_outbox
  where status in ('sent', 'failed')
    and created_at < clock_timestamp() - make_interval(days => v_days);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.purge_push_notification_jobs(integer) from public, anon, authenticated;
grant execute on function public.purge_push_notification_jobs(integer) to service_role;
