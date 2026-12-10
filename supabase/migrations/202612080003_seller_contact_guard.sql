-- PhoneK: prevent bulk extraction of seller phone numbers.
--
-- get_seller_contact used to return any seller's phone to any authenticated
-- caller with no limit or audit trail. This migration records each distinct
-- reveal and caps how many different sellers one account may reveal per hour
-- and per day. Repeated reveals of the same seller within 24h are free.

create table if not exists public.seller_contact_events (
  id bigserial primary key,
  requester_id uuid not null,
  seller_id uuid not null,
  created_at timestamptz not null default now()
);

create index if not exists seller_contact_events_requester_time_idx
  on public.seller_contact_events (requester_id, created_at desc);

create index if not exists seller_contact_events_pair_time_idx
  on public.seller_contact_events (requester_id, seller_id, created_at desc);

alter table public.seller_contact_events enable row level security;

drop policy if exists seller_contact_events_no_direct_access on public.seller_contact_events;
create policy seller_contact_events_no_direct_access
  on public.seller_contact_events for all to anon, authenticated
  using (false) with check (false);

revoke all on table public.seller_contact_events from anon, authenticated;

create or replace function public.get_seller_contact(seller_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  requester uuid := auth.uid();
  hourly_count integer;
  daily_count integer;
  already_revealed boolean;
  result jsonb;
begin
  if requester is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if seller_id is null then
    raise exception 'Seller is required' using errcode = '22023';
  end if;

  -- Serialize lookups per requester so concurrent calls cannot race past
  -- the hourly/daily quotas.
  perform pg_advisory_xact_lock(hashtextextended(requester::text, 0));

  select exists (
    select 1 from public.seller_contact_events e
    where e.requester_id = requester
      and e.seller_id = get_seller_contact.seller_id
      and e.created_at > now() - interval '24 hours'
  ) into already_revealed;

  if not already_revealed then
    select count(*) into hourly_count
    from public.seller_contact_events e
    where e.requester_id = requester
      and e.created_at > now() - interval '1 hour';

    select count(*) into daily_count
    from public.seller_contact_events e
    where e.requester_id = requester
      and e.created_at > now() - interval '1 day';

    if hourly_count >= 20 or daily_count >= 100 then
      raise exception 'Contact lookup limit reached' using errcode = '42901';
    end if;

    insert into public.seller_contact_events (requester_id, seller_id)
    values (requester, get_seller_contact.seller_id);
  end if;

  select jsonb_build_object('phone', p.phone, 'whatsapp', p.whatsapp)
  into result
  from public.profiles p
  where p.id = get_seller_contact.seller_id;

  return coalesce(result, '{}'::jsonb);
end;
$$;

revoke execute on function public.get_seller_contact(uuid) from public, anon;
grant execute on function public.get_seller_contact(uuid) to authenticated;

comment on function public.get_seller_contact(uuid) is
  'Returns a seller contact while enforcing per-requester reveal limits.';
