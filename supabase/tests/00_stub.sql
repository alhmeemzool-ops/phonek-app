-- Minimal schema used only by the SQL security tests.
-- It mirrors the columns and roles referenced by the PhoneK migrations under
-- test. It is NOT a replacement for the production schema.

\set ON_ERROR_STOP on

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin;
  end if;
end;
$$;

create schema if not exists auth;
create schema if not exists storage;

create or replace function auth.uid()
returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create or replace function auth.jwt()
returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
$$;

create or replace function auth.role()
returns text language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), '');
$$;

-- Replaced by 202612080007_admin_identity_hardening.sql before tests run.
create or replace function public.is_admin()
returns boolean language sql stable as $$ select false $$;

create table if not exists storage.buckets (
  id text primary key,
  name text,
  public boolean default false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

create table if not exists storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text,
  name text,
  owner uuid
);

alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select, insert on storage.objects to authenticated;

create or replace function storage.foldername(name text)
returns text[] language plpgsql immutable as $$
declare
  parts text[];
begin
  parts := string_to_array(name, '/');
  if array_length(parts, 1) is null or array_length(parts, 1) <= 1 then
    return '{}'::text[];
  end if;
  return parts[1:array_length(parts, 1) - 1];
end;
$$;

create table public.profiles (
  id uuid primary key,
  name text,
  phone text,
  whatsapp text,
  city text,
  is_admin boolean not null default false,
  is_shop boolean not null default false,
  is_verified_store boolean not null default false,
  shop_verification_status text not null default 'none'
);

alter table public.profiles enable row level security;

create policy profiles_self_read on public.profiles
  for select to authenticated
  using (auth.uid() = id or public.is_admin());

create policy profiles_shop_owner_update on public.profiles
  for update to authenticated
  using (auth.uid() = id and is_shop = true)
  with check (auth.uid() = id and is_shop = true);

create policy profiles_admin_update on public.profiles
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

grant select, insert, update on public.profiles to authenticated;

create table public.listings (
  id uuid primary key,
  seller_id uuid not null,
  title text,
  brand text,
  price integer,
  description text,
  image_urls text[],
  condition text,
  storage text,
  ram text,
  city text,
  damage_notes text,
  battery_health_percent integer,
  status text not null default 'pending_review',
  is_featured boolean not null default false,
  view_count integer not null default 0,
  reviewed_at timestamptz,
  reviewed_by uuid,
  rejection_reason text
);

alter table public.listings enable row level security;

create policy listings_public_read on public.listings
  for select to anon, authenticated
  using (status = 'active' or seller_id = auth.uid() or public.is_admin());

create policy listings_seller_insert on public.listings
  for insert to authenticated
  with check (seller_id = auth.uid());

create policy listings_seller_update on public.listings
  for update to authenticated
  using (seller_id = auth.uid())
  with check (seller_id = auth.uid());

create policy listings_admin_all on public.listings
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

grant select on public.listings to anon, authenticated;
grant insert, update, delete on public.listings to authenticated;

create or replace function public.increment_listing_view(p_listing_id uuid)
returns void language sql security definer set search_path = ''
as $$
  update public.listings
  set view_count = coalesce(view_count, 0) + 1
  where id = p_listing_id
    and status = 'active'
    and seller_id is distinct from auth.uid();
$$;

grant execute on function public.increment_listing_view(uuid) to anon, authenticated;

create table public.chat_threads (
  id uuid primary key,
  buyer_id uuid,
  seller_id uuid
);

create table public.chat_messages (
  id uuid primary key,
  thread_id uuid,
  sender_id uuid,
  type text,
  payload jsonb
);

grant select on public.chat_threads to authenticated;
grant select, insert, update on public.chat_messages to authenticated;

alter table public.listings
  add column if not exists accepts_swap boolean not null default false,
  add column if not exists price_on_call boolean not null default false,
  add column if not exists old_price integer,
  add column if not exists price_is_negotiable boolean not null default true,
  add column if not exists has_box boolean not null default true,
  add column if not exists has_charger boolean not null default true,
  add column if not exists has_invoice boolean not null default false,
  add column if not exists has_earphones boolean not null default false,
  add column if not exists warranty text,
  add column if not exists offer_discount_percent integer;
alter table public.chat_threads
  add column if not exists listing_id uuid;
alter table public.chat_messages
  add column if not exists text text,
  add column if not exists status text not null default 'sent',
  add column if not exists offer_amount integer,
  add column if not exists created_at timestamptz not null default now();

create table public.shop_subscriptions (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null,
  status text not null default 'pending' check (status in ('pending','active','rejected','ended')),
  requested_at timestamptz not null default now(),
  starts_at timestamptz,
  ends_at timestamptz,
  payment_proof_path text,
  document_path text,
  reviewed_by uuid
);

create table public.accessories (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null,
  title text not null,
  category text not null,
  price integer not null check (price >= 0),
  city text not null,
  description text not null default '',
  image_urls text[] not null default '{}',
  status text not null default 'pending_review'
    check (status in ('pending_review','active','rejected','expired')),
  created_at timestamptz not null default now()
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null,
  listing_id uuid,
  reported_user_id uuid,
  reason text not null check (reason in ('scam','wrong_info','prohibited','harassment','other')),
  details text not null default '',
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  admin_note text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.reports enable row level security;
grant select, insert, update on public.reports to authenticated;
drop policy if exists reports_read_own on public.reports;
create policy reports_read_own on public.reports
  for select to authenticated
  using (auth.uid() = reporter_id or public.is_admin());

create table public.shop_offers (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null,
  title text not null,
  discount_percent integer not null check (discount_percent between 1 and 90),
  starts_at timestamptz not null,
  ends_at timestamptz not null
);
alter table public.shop_offers enable row level security;
grant select, insert, update, delete on public.shop_offers to authenticated;
drop policy if exists shop_offers_owner_write on public.shop_offers;
create policy shop_offers_owner_write on public.shop_offers
  for all to authenticated
  using (auth.uid() = shop_id)
  with check (auth.uid() = shop_id);

create table public.shop_offer_items (
  offer_id uuid not null references public.shop_offers(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  primary key (offer_id, listing_id)
);
alter table public.shop_offer_items enable row level security;
grant select, insert, update, delete on public.shop_offer_items to authenticated;
drop policy if exists shop_offer_items_owner_write on public.shop_offer_items;
create policy shop_offer_items_owner_write on public.shop_offer_items
  for all to authenticated
  using (exists (select 1 from public.shop_offers o where o.id = offer_id and o.shop_id = auth.uid()))
  with check (exists (select 1 from public.shop_offers o where o.id = offer_id and o.shop_id = auth.uid()));
drop policy if exists shop_offer_items_public_read on public.shop_offer_items;
create policy shop_offer_items_public_read on public.shop_offer_items
  for select to anon, authenticated
  using (exists (select 1 from public.shop_offers o where o.id = offer_id and o.ends_at > now()));

create table public.shop_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  shop_name text not null,
  phone text not null,
  city text not null,
  latitude double precision not null,
  longitude double precision not null,
  address text,
  verification_status text not null default 'pending'
    check (verification_status in ('pending','approved','rejected')),
  liveness_status text not null default 'pending_provider',
  identity_match_status text not null default 'pending_provider',
  reviewer_id uuid,
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  face_photo_path text,
  liveness_video_path text,
  identity_photo_path text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  kyc_provider text,
  kyc_session_id text,
  kyc_result text not null default 'pending',
  kyc_verified_at timestamptz,
  location_accuracy_m double precision,
  consented_at timestamptz
);

create table public.shop_verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  shop_name text not null,
  phone text not null,
  city text not null,
  address text,
  status text not null default 'pending',
  reviewed_by uuid,
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz not null default now(),
  identity_image_path text,
  identity_video_path text
);

create table public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  token text not null,
  platform text not null default 'android',
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  unique(user_id, token)
);

create table public.feature_credits (
  user_id uuid primary key,
  days_available integer not null default 0 check (days_available >= 0)
);

create table public.listing_boosts (
  listing_id uuid not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  primary key (listing_id, starts_at),
  check (ends_at > starts_at)
);

create table public.phone_catalog_suggestions (
  id uuid primary key default gen_random_uuid(),
  brand text,
  model text,
  suggested_by uuid,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);
alter table public.phone_catalog_suggestions enable row level security;
grant insert on public.phone_catalog_suggestions to anon, authenticated;
drop policy if exists "catalog suggestions insert" on public.phone_catalog_suggestions;
create policy "catalog suggestions insert"
  on public.phone_catalog_suggestions for insert to anon, authenticated
  with check (
    length(coalesce(brand, '')) between 1 and 80
    and (model is null or length(model) between 1 and 160)
    and status = 'pending'
  );

create or replace view public.public_shop_profiles as
  select id, name, phone, whatsapp from public.profiles where is_shop = true;
grant select on public.public_shop_profiles to anon, authenticated;

create table public.phone_otp_challenges (
  id uuid primary key default gen_random_uuid(),
  phone_e164 text not null,
  code_hash text not null,
  purpose text not null default 'login',
  attempts integer not null default 0,
  max_attempts integer not null default 5,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  last_sent_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table public.phone_otp_rate_limits (
  key_hash text primary key,
  window_started_at timestamptz not null,
  request_count integer not null default 0
);

grant usage on schema public to service_role;
grant all on public.phone_otp_challenges to service_role;
grant all on public.phone_otp_rate_limits to service_role;

create or replace function public.assert_true(cond boolean, msg text)
returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then
    raise exception 'ASSERT FAILED: %', msg;
  end if;
end;
$$;

create or replace function public.expect_sqlstate(p_sql text, p_state text, p_msg text)
returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlstate <> p_state then
      raise exception 'ASSERT FAILED: % (expected %, got %: %)',
        p_msg, p_state, sqlstate, sqlerrm;
    end if;
    return;
  end;
  raise exception 'ASSERT FAILED: % (expected error %, statement succeeded)',
    p_msg, p_state;
end;
$$;

grant execute on function public.assert_true(boolean, text) to public;
grant execute on function public.expect_sqlstate(text, text, text) to public;
