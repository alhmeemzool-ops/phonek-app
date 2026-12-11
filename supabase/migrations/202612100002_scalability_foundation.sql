-- PhoneK scalability foundation (phase 1).
-- Safe additive indexes plus an atomic per-account seller-contact rate limit.
-- Apply only after reviewing the live migration history on a staging/active project.

-- 06: Indexes for query patterns verified in the Flutter client and Edge Function.
-- Keep indexes narrow and workload-specific; do not index every column.
create index if not exists listings_active_created_at_idx
  on public.listings (created_at desc)
  where status = 'active';

create index if not exists listings_seller_created_at_idx
  on public.listings (seller_id, created_at desc);

create index if not exists chat_threads_buyer_created_at_idx
  on public.chat_threads (buyer_id, created_at desc);

create index if not exists chat_threads_seller_created_at_idx
  on public.chat_threads (seller_id, created_at desc);

create index if not exists chat_messages_thread_created_at_idx
  on public.chat_messages (thread_id, created_at desc);

create index if not exists listing_events_seller_created_at_idx
  on public.listing_events (seller_id, created_at desc);

create index if not exists push_tokens_user_enabled_idx
  on public.push_tokens (user_id, enabled)
  where enabled = true;

-- 04: Bounded server-side rate limiting for private seller contact disclosure.
-- One row per account/action is updated atomically, so concurrent requests cannot
-- bypass the limit by racing separate read-then-write operations.
create schema if not exists private;

create table if not exists private.api_rate_limits (
  actor_id uuid not null references auth.users(id) on delete cascade,
  action text not null,
  window_started_at timestamptz not null,
  request_count integer not null check (request_count >= 0),
  primary key (actor_id, action)
);

revoke all on table private.api_rate_limits from public, anon, authenticated;

-- Shared atomic limiter for authenticated Edge Function actions. The caller
-- must derive p_actor_id from a verified JWT; only service_role may execute it.
create or replace function public.consume_api_rate_limit(
  p_actor_id uuid,
  p_action text,
  p_window_seconds integer,
  p_max_requests integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $rate_limit$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_hits integer;
begin
  if p_actor_id is null
     or p_action is null
     or length(p_action) > 64
     or p_action !~ '^[a-z][a-z0-9:_-]*$'
     or p_window_seconds is null
     or p_window_seconds < 1
     or p_window_seconds > 86400
     or p_max_requests is null
     or p_max_requests < 1
     or p_max_requests > 10000 then
    raise exception 'Invalid rate limit input' using errcode = '22023';
  end if;

  insert into private.api_rate_limits as rl (
    actor_id, action, window_started_at, request_count
  )
  values (p_actor_id, p_action, v_now, 1)
  on conflict (actor_id, action) do update
    set window_started_at = case
          when rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
            then v_now
          else rl.window_started_at
        end,
        request_count = case
          when rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
            then 1
          else rl.request_count + 1
        end
    where rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
       or rl.request_count < p_max_requests
  returning request_count into v_hits;

  return v_hits is not null;
end;
$rate_limit$;

revoke all on function public.consume_api_rate_limit(uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_api_rate_limit(uuid, text, integer, integer) to service_role;
create or replace function public.get_seller_contact(seller_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_hits integer;
  v_result jsonb;
  v_now timestamptz := clock_timestamp();
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  -- Limit any account to 30 seller-contact lookups per rolling fixed hour.
  -- The counter is global to the actor, not per seller, to reduce bulk scraping.
  insert into private.api_rate_limits as rl (
    actor_id, action, window_started_at, request_count
  )
  values (v_actor, 'seller_contact', v_now, 1)
  on conflict (actor_id, action) do update
    set window_started_at = case
          when rl.window_started_at <= v_now - interval '1 hour'
            then v_now
          else rl.window_started_at
        end,
        request_count = case
          when rl.window_started_at <= v_now - interval '1 hour'
            then 1
          else rl.request_count + 1
        end
    where rl.window_started_at <= v_now - interval '1 hour'
       or rl.request_count < 30
  returning request_count into v_hits;

  if v_hits is null then
    raise exception 'RATE_LIMITED: too many seller contact lookups'
      using errcode = 'PT429';
  end if;

  select jsonb_build_object('phone', p.phone, 'whatsapp', p.whatsapp)
    into v_result
  from public.profiles p
  where p.id = seller_id;

  return coalesce(v_result, '{}'::jsonb);
end;
$$;

revoke execute on function public.get_seller_contact(uuid) from public, anon;
grant execute on function public.get_seller_contact(uuid) to authenticated;

comment on table private.api_rate_limits is
  'Atomic server-side rate-limit counters. Not exposed to the Supabase Data API.';
comment on function public.get_seller_contact(uuid) is
  'Returns seller contact details to authenticated users with a 30-lookups-per-hour per-account limit.';

     or p_window_seconds is null
     or p_window_seconds < 1
     or p_window_seconds > 86400
     or p_max_requests is null
     or p_max_requests < 1
     or p_max_requests > 10000 then
    raise exception 'Invalid rate limit input' using errcode = '22023';
  end if;

  insert into private.api_rate_limits as rl (
    actor_id, action, window_started_at, request_count
  )
  values (p_actor_id, p_action, v_now, 1)
  on conflict (actor_id, action) do update
    set window_started_at = case
          when rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
            then v_now
          else rl.window_started_at
        end,
        request_count = case
          when rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
            then 1
          else rl.request_count + 1
        end
    where rl.window_started_at <= v_now - pg_catalog.make_interval(secs => p_window_seconds)
       or rl.request_count < p_max_requests
  returning request_count into v_hits;

  return v_hits is not null;
end;
$;

revoke all on function public.consume_api_rate_limit(uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_api_rate_limit(uuid, text, integer, integer) to service_role;

create or replace function public.get_seller_contact(seller_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_hits integer;
  v_result jsonb;
  v_now timestamptz := clock_timestamp();
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  -- Limit any account to 30 seller-contact lookups per rolling fixed hour.
  -- The counter is global to the actor, not per seller, to reduce bulk scraping.
  insert into private.api_rate_limits as rl (
    actor_id, action, window_started_at, request_count
  )
  values (v_actor, 'seller_contact', v_now, 1)
  on conflict (actor_id, action) do update
    set window_started_at = case
          when rl.window_started_at <= v_now - interval '1 hour'
            then v_now
          else rl.window_started_at
        end,
        request_count = case
          when rl.window_started_at <= v_now - interval '1 hour'
            then 1
          else rl.request_count + 1
        end
    where rl.window_started_at <= v_now - interval '1 hour'
       or rl.request_count < 30
  returning request_count into v_hits;

  if v_hits is null then
    raise exception 'RATE_LIMITED: too many seller contact lookups'
      using errcode = 'PT429';
  end if;

  select jsonb_build_object('phone', p.phone, 'whatsapp', p.whatsapp)
    into v_result
  from public.profiles p
  where p.id = seller_id;

  return coalesce(v_result, '{}'::jsonb);
end;
$$;

revoke execute on function public.get_seller_contact(uuid) from public, anon;
grant execute on function public.get_seller_contact(uuid) to authenticated;

comment on table private.api_rate_limits is
  'Atomic server-side rate-limit counters. Not exposed to the Supabase Data API.';
comment on function public.get_seller_contact(uuid) is
  'Returns seller contact details to authenticated users with a 30-lookups-per-hour per-account limit.';
