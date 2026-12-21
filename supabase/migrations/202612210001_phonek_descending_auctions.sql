-- PhoneK descending auction engine v1.1.
-- Additive schema only. All money/status transitions are server-authoritative.
create table if not exists public.auction_settings (
  singleton boolean primary key default true check (singleton),
  minimum_account_age_days integer not null default 0 check (minimum_account_age_days >= 0),
  updated_at timestamptz not null default now()
);
insert into public.auction_settings(singleton) values (true) on conflict (singleton) do nothing;

create table if not exists public.auctions (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  start_price integer not null check (start_price > 0),
  step_amount integer not null default 5000 check (step_amount > 0),
  step_size integer not null default 20 check (step_size > 0),
  participants_count integer not null default 0 check (participants_count >= 0),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'DRAFT' check (status in ('DRAFT','PENDING','ACTIVE','ENDED','RESERVED','SOLD','COMPLETED','NO_SALE','CANCELLED')),
  final_price integer check (final_price is null or final_price >= 0),
  closed_at timestamptz,
  reserved_by uuid references auth.users(id),
  reserved_until timestamptz,
  buyer_id uuid references auth.users(id),
  purchase_deadline timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint auctions_duration_check check (ends_at > starts_at and ends_at <= starts_at + interval '7 days'),
  constraint auctions_reservation_pair check ((reserved_by is null) = (reserved_until is null))
);
create unique index if not exists auctions_one_live_per_listing
  on public.auctions(listing_id)
  where status in ('DRAFT','PENDING','ACTIVE','ENDED','RESERVED','SOLD');

create table if not exists public.auction_participants (
  auction_id uuid not null references public.auctions(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (auction_id,user_id)
);
create index if not exists auction_participants_user_created_idx on public.auction_participants(user_id,created_at desc);

create table if not exists public.auction_price_events (
  id bigint generated always as identity primary key,
  auction_id uuid not null references public.auctions(id) on delete restrict,
  participants_count integer not null,
  price_before integer not null,
  price_after integer not null,
  created_at timestamptz not null default now(),
  unique(auction_id,participants_count)
);

create table if not exists public.auction_deposits (
  id uuid primary key default gen_random_uuid(),
  auction_id uuid not null references public.auctions(id) on delete restrict,
  buyer_id uuid not null references auth.users(id) on delete restrict,
  amount integer not null check (amount > 0),
  status text not null default 'PENDING_VERIFICATION'
    check (status in ('PENDING','PENDING_VERIFICATION','CONFIRMED','REFUNDED','FORFEITED')),
  payment_method text not null default 'manual_transfer' check (payment_method in ('manual_transfer','provider')),
  receipt_path text,
  provider_reference text unique,
  idempotency_key text not null,
  terms_version text not null,
  terms_accepted_at timestamptz not null,
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(buyer_id,idempotency_key)
);
create unique index if not exists auction_one_confirmed_deposit on public.auction_deposits(auction_id) where status='CONFIRMED';

create table if not exists public.auction_audit_logs (
  id bigint generated always as identity primary key,
  auction_id uuid not null references public.auctions(id) on delete restrict,
  actor_id uuid,
  action text not null,
  reason text,
  before_data jsonb,
  after_data jsonb,
  created_at timestamptz not null default now()
);

alter table public.auction_settings enable row level security;
alter table public.auctions enable row level security;
alter table public.auction_participants enable row level security;
alter table public.auction_price_events enable row level security;
alter table public.auction_deposits enable row level security;
alter table public.auction_audit_logs enable row level security;

drop policy if exists auction_settings_read on public.auction_settings;
create policy auction_settings_read on public.auction_settings for select to authenticated using (true);
drop policy if exists auctions_read on public.auctions;
create policy auctions_read on public.auctions for select to authenticated
using (status in ('ACTIVE','ENDED','RESERVED','SOLD','COMPLETED','NO_SALE') or seller_id=(select auth.uid()) or public.is_admin());
drop policy if exists auction_participants_read on public.auction_participants;
create policy auction_participants_read on public.auction_participants for select to authenticated
using (user_id=(select auth.uid()) or public.is_admin());
drop policy if exists auction_price_events_read on public.auction_price_events;
create policy auction_price_events_read on public.auction_price_events for select to authenticated
using (exists(select 1 from public.auctions a where a.id=auction_id and (a.status <> 'DRAFT' or a.seller_id=(select auth.uid()) or public.is_admin())));
drop policy if exists auction_deposits_read on public.auction_deposits;
create policy auction_deposits_read on public.auction_deposits for select to authenticated
using (buyer_id=(select auth.uid()) or public.is_admin());
drop policy if exists auction_audit_read on public.auction_audit_logs;
create policy auction_audit_read on public.auction_audit_logs for select to authenticated using (public.is_admin());

revoke all on public.auction_settings,public.auctions,public.auction_participants,public.auction_price_events,public.auction_deposits,public.auction_audit_logs from anon,authenticated;
grant select on public.auction_settings,public.auctions,public.auction_participants,public.auction_price_events,public.auction_deposits,public.auction_audit_logs to authenticated;
grant select,insert,update,delete on public.auctions to service_role;
grant select,insert,update,delete on public.auction_settings,public.auction_participants,public.auction_price_events,public.auction_deposits,public.auction_audit_logs to service_role;
grant usage,select on sequence public.auction_price_events_id_seq, public.auction_audit_logs_id_seq to service_role;

create or replace function public.auction_current_price(p_auction_id uuid)
returns integer language sql stable security invoker set search_path=''
as $$
 select greatest(0, a.start_price - ((a.participants_count / a.step_size) * a.step_amount))
 from public.auctions a where a.id=p_auction_id
$$;
revoke all on function public.auction_current_price(uuid) from public;
grant execute on function public.auction_current_price(uuid) to authenticated;

create or replace function public.auction_create(p_listing_id uuid,p_start_price integer,p_duration_hours integer)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_listing public.listings%rowtype; v_id uuid;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_start_price is null or p_start_price<=0 or p_duration_hours not between 1 and 168 then
   raise exception 'Invalid auction price or duration' using errcode='22023';
 end if;
 select * into v_listing from public.listings where id=p_listing_id for update;
 if not found or v_listing.seller_id<>v_uid or v_listing.status<>'active' then
   raise exception 'Listing unavailable or not owned by seller' using errcode='42501';
 end if;
 if v_listing.price_on_call then raise exception 'Call-for-price listings cannot enter auction'; end if;
 insert into public.auctions(listing_id,seller_id,start_price,starts_at,ends_at,status)
 values(p_listing_id,v_uid,p_start_price,now(),now()+make_interval(hours=>p_duration_hours),'PENDING')
 returning id into v_id;
 insert into public.auction_audit_logs(auction_id,actor_id,action,after_data)
 values(v_id,v_uid,'SUBMITTED',jsonb_build_object('start_price',p_start_price,'duration_hours',p_duration_hours));
 return v_id;
end $$;

create or replace function public.auction_admin_review(p_auction_id uuid,p_approve boolean,p_reason text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare v public.auctions%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only' using errcode='42501'; end if;
 select * into v from public.auctions where id=p_auction_id for update;
 if not found or v.status<>'PENDING' then raise exception 'Auction is not pending'; end if;
 if p_approve then
   update public.auctions set status='ACTIVE',starts_at=now(),ends_at=now()+(v.ends_at-v.starts_at),updated_at=now() where id=p_auction_id;
 else
   update public.auctions set status='CANCELLED',updated_at=now() where id=p_auction_id;
 end if;
 insert into public.auction_audit_logs(auction_id,actor_id,action,reason,before_data,after_data)
 values(p_auction_id,auth.uid(),case when p_approve then 'APPROVED' else 'REJECTED' end,p_reason,to_jsonb(v),
        jsonb_build_object('status',case when p_approve then 'ACTIVE' else 'CANCELLED' end));
end $$;

create or replace function public.auction_participate(p_auction_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v public.auctions%rowtype; v_uid uuid:=auth.uid(); v_count integer; v_before integer; v_after integer; v_min_age integer;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v from public.auctions where id=p_auction_id for update;
 if not found or v.status<>'ACTIVE' or clock_timestamp()<v.starts_at or clock_timestamp()>=v.ends_at then
   raise exception 'Auction is not accepting participation';
 end if;
 if v.seller_id=v_uid then raise exception 'Seller cannot participate'; end if;
 if not exists(select 1 from public.profiles p where p.id=v_uid and p.phone_verified=true) then
   raise exception 'Verified phone required';
 end if;
 select minimum_account_age_days into v_min_age from public.auction_settings where singleton=true;
 if exists(select 1 from public.auction_settings where singleton=true)
    and (select created_at from auth.users where id=v_uid) > now()-make_interval(days=>v_min_age) then
   raise exception 'Account is too new to participate';
 end if;
 insert into public.auction_participants(auction_id,user_id) values(p_auction_id,v_uid)
 on conflict do nothing;
 if not found then raise exception 'Already participated'; end if;
 v_count:=v.participants_count+1;
 v_before:=greatest(0,v.start_price-((v.participants_count/v.step_size)*v.step_amount));
 v_after:=greatest(0,v.start_price-((v_count/v.step_size)*v.step_amount));
 update public.auctions set participants_count=v_count,updated_at=now() where id=p_auction_id;
 if v_count % v.step_size=0 then
   insert into public.auction_price_events(auction_id,participants_count,price_before,price_after)
   values(p_auction_id,v_count,v_before,v_after);
 end if;
 return jsonb_build_object('participants_count',v_count,'price',v_after,'price_dropped',v_count % v.step_size=0);
end $$;

create or replace function public.auction_close_due(p_auction_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v public.auctions%rowtype;
begin
 select * into v from public.auctions where id=p_auction_id for update;
 if not found or v.status<>'ACTIVE' or clock_timestamp()<v.ends_at then return; end if;
 update public.auctions set status='ENDED',
   final_price=greatest(0,v.start_price-((v.participants_count/v.step_size)*v.step_amount)),
   closed_at=clock_timestamp(),updated_at=now() where id=p_auction_id;
 insert into public.auction_audit_logs(auction_id,action,before_data,after_data)
 values(p_auction_id,'CLOSED',to_jsonb(v),jsonb_build_object('final_price',greatest(0,v.start_price-((v.participants_count/v.step_size)*v.step_amount))));
end $$;

create or replace function public.auction_reserve(p_auction_id uuid)
returns timestamptz language plpgsql security definer set search_path=''
as $$
declare v public.auctions%rowtype; v_uid uuid:=auth.uid(); v_until timestamptz; v_attempts integer;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v from public.auctions where id=p_auction_id for update;
 if not found or v.status not in ('ENDED','RESERVED') then raise exception 'Auction is not available'; end if;
 if v.seller_id=v_uid then raise exception 'Seller cannot buy own listing'; end if;
 if v.closed_at is null or clock_timestamp()>v.closed_at+interval '1 hour' then
   update public.auctions set status='NO_SALE',updated_at=now() where id=p_auction_id;
   raise exception 'Purchase window expired';
 end if;
 if v.status='RESERVED' and v.reserved_until>now() then
   if v.reserved_by=v_uid then return v.reserved_until; end if;
   raise exception 'Temporarily reserved';
 end if;
 select count(*) into v_attempts from public.auction_audit_logs
 where auction_id=p_auction_id and actor_id=v_uid and action='RESERVATION_GRANTED';
 if v_attempts>=2 then raise exception 'Reservation limit reached'; end if;
 v_until:=least(now()+interval '1 hour',v.closed_at+interval '1 hour');
 update public.auctions set status='RESERVED',reserved_by=v_uid,reserved_until=v_until,updated_at=now() where id=p_auction_id;
 insert into public.auction_audit_logs(auction_id,actor_id,action,after_data)
 values(p_auction_id,v_uid,'RESERVATION_GRANTED',jsonb_build_object('reserved_until',v_until));
 return v_until;
end $$;

create or replace function public.auction_submit_manual_deposit(
 p_auction_id uuid,p_receipt_path text,p_idempotency_key text,p_terms_version text,p_terms_accepted boolean
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v public.auctions%rowtype; v_uid uuid:=auth.uid(); v_id uuid; v_amount integer;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not coalesce(p_terms_accepted,false) or nullif(trim(p_terms_version),'') is null then raise exception 'Deposit terms must be accepted'; end if;
 if nullif(trim(p_receipt_path),'') is null or length(p_receipt_path)>500 then raise exception 'Receipt required'; end if;
 if position(v_uid::text || '/' || p_auction_id::text || '/' in p_receipt_path) <> 1 then raise exception 'Invalid receipt path'; end if;
 if nullif(trim(p_idempotency_key),'') is null then raise exception 'Idempotency key required'; end if;
 select * into v from public.auctions where id=p_auction_id for update;
 if not found or v.status<>'RESERVED' or v.reserved_by<>v_uid or v.reserved_until<=now() then raise exception 'Reservation expired'; end if;
 v_amount:=ceil(v.final_price*0.05/100.0)::integer*100;
 insert into public.auction_deposits(auction_id,buyer_id,amount,payment_method,receipt_path,idempotency_key,terms_version,terms_accepted_at)
 values(p_auction_id,v_uid,v_amount,'manual_transfer',p_receipt_path,p_idempotency_key,p_terms_version,now())
 on conflict(buyer_id,idempotency_key) do update set idempotency_key=excluded.idempotency_key
 returning id into v_id;
 return v_id;
end $$;

create or replace function public.auction_admin_confirm_deposit(p_deposit_id uuid,p_confirm boolean,p_reason text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare d public.auction_deposits%rowtype; a public.auctions%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only' using errcode='42501'; end if;
 select * into d from public.auction_deposits where id=p_deposit_id for update;
 if not found or d.status not in ('PENDING_VERIFICATION','PENDING') then raise exception 'Deposit not reviewable'; end if;
 select * into a from public.auctions where id=d.auction_id for update;
 if p_confirm then
   if a.status<>'RESERVED' or a.reserved_by<>d.buyer_id or d.created_at>a.reserved_until then raise exception 'Reservation no longer valid'; end if;
   update public.auction_deposits set status='CONFIRMED',reviewed_by=auth.uid(),reviewed_at=now() where id=p_deposit_id;
   update public.auctions set status='SOLD',buyer_id=d.buyer_id,purchase_deadline=now()+interval '72 hours',updated_at=now() where id=a.id;
   update public.listings set status='sold' where id=a.listing_id and seller_id=a.seller_id;
 else
   update public.auction_deposits set status='FORFEITED',reviewed_by=auth.uid(),reviewed_at=now() where id=p_deposit_id;
   update public.auctions set status='ENDED',reserved_by=null,reserved_until=null,updated_at=now() where id=a.id;
 end if;
 insert into public.auction_audit_logs(auction_id,actor_id,action,reason,before_data,after_data)
 values(a.id,auth.uid(),case when p_confirm then 'DEPOSIT_CONFIRMED' else 'DEPOSIT_REJECTED' end,p_reason,to_jsonb(a),
        jsonb_build_object('deposit_id',p_deposit_id,'confirmed',p_confirm));
end $$;

create or replace function public.auction_complete(p_auction_id uuid,p_received boolean,p_dispute_note text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare a public.auctions%rowtype;
begin
 select * into a from public.auctions where id=p_auction_id for update;
 if not found or a.status<>'SOLD' or a.buyer_id<>auth.uid() then raise exception 'Buyer or sale state invalid' using errcode='42501'; end if;
 if not p_received then
   insert into public.auction_audit_logs(auction_id,actor_id,action,reason,before_data)
   values(a.id,auth.uid(),'DELIVERY_DISPUTE',p_dispute_note,to_jsonb(a));
   return;
 end if;
 update public.auctions set status='COMPLETED',updated_at=now() where id=a.id;
 insert into public.auction_audit_logs(auction_id,actor_id,action,before_data,after_data)
 values(a.id,auth.uid(),'BUYER_CONFIRMED_RECEIPT',to_jsonb(a),jsonb_build_object('status','COMPLETED'));
end $$;

-- Listing data cannot be altered/deleted while a live auction owns it.
create or replace function public.guard_listing_during_auction()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if exists(select 1 from public.auctions a where a.listing_id=old.id and a.status in ('PENDING','ACTIVE','ENDED','RESERVED','SOLD')) then
   if tg_op='DELETE' then raise exception 'Listing is locked by an auction'; end if;
   if new.seller_id is distinct from old.seller_id or new.title is distinct from old.title
      or new.brand is distinct from old.brand or new.price is distinct from old.price
      or new.image_urls is distinct from old.image_urls or new.description is distinct from old.description
      or new.storage is distinct from old.storage or new.ram is distinct from old.ram
      or new.city is distinct from old.city then
     raise exception 'Listing data is locked by an auction';
   end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
drop trigger if exists guard_listing_during_auction on public.listings;
create trigger guard_listing_during_auction before update or delete on public.listings
for each row execute function public.guard_listing_during_auction();

revoke all on function public.auction_create(uuid,integer,integer),
 public.auction_admin_review(uuid,boolean,text),public.auction_participate(uuid),
 public.auction_close_due(uuid),public.auction_reserve(uuid),
 public.auction_submit_manual_deposit(uuid,text,text,text,boolean),
 public.auction_admin_confirm_deposit(uuid,boolean,text),
 public.auction_complete(uuid,boolean,text) from public,anon;
grant execute on function public.auction_create(uuid,integer,integer),
 public.auction_participate(uuid),public.auction_reserve(uuid),
 public.auction_submit_manual_deposit(uuid,text,text,text,boolean),
 public.auction_complete(uuid,boolean,text) to authenticated;
grant execute on function public.auction_admin_review(uuid,boolean,text),
 public.auction_admin_confirm_deposit(uuid,boolean,text),
 public.auction_close_due(uuid) to authenticated,service_role;

comment on table public.auctions is 'PhoneK descending auction records; price is computed from participant count.';
comment on table public.auction_deposits is 'Manual deposit verification for launch; funds are not automatically transferred by this table.';

-- Private receipt bucket. A buyer can upload/read only their own auction receipt;
-- admins can inspect receipts through the authenticated review screen.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('auction-deposits','auction-deposits',false,5242880,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=5242880,
 allowed_mime_types=array['image/jpeg','image/png','image/webp','application/pdf'];
drop policy if exists auction_receipt_owner_insert on storage.objects;
create policy auction_receipt_owner_insert on storage.objects for insert to authenticated
with check(bucket_id='auction-deposits' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists auction_receipt_owner_read on storage.objects;
create policy auction_receipt_owner_read on storage.objects for select to authenticated
using(bucket_id='auction-deposits' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_admin()));
drop policy if exists auction_receipt_owner_update on storage.objects;
create policy auction_receipt_owner_update on storage.objects for update to authenticated
using(bucket_id='auction-deposits' and (storage.foldername(name))[1]=auth.uid()::text)
with check(bucket_id='auction-deposits' and (storage.foldername(name))[1]=auth.uid()::text);


-- Idempotent maintenance entry point for pg_cron or a trusted scheduled worker.
create or replace function public.auction_maintenance()
returns integer language plpgsql security definer set search_path=''
as $$
declare v record; v_count integer:=0;
begin
 for v in select id from public.auctions where status='ACTIVE' and ends_at<=clock_timestamp() order by ends_at limit 500 loop
   perform public.auction_close_due(v.id); v_count:=v_count+1;
 end loop;
 for v in select a.id from public.auctions a where a.status='RESERVED' and a.reserved_until<=clock_timestamp() and not exists(select 1 from public.auction_deposits d where d.auction_id=a.id and d.buyer_id=a.reserved_by and d.status in ('PENDING','PENDING_VERIFICATION')) order by a.reserved_until limit 500 loop
   update public.auctions set status='ENDED',reserved_by=null,reserved_until=null,updated_at=now()
   where id=v.id and status='RESERVED' and reserved_until<=clock_timestamp() and not exists(select 1 from public.auction_deposits d where d.auction_id=v.id and d.buyer_id=public.auctions.reserved_by and d.status in ('PENDING','PENDING_VERIFICATION'));
   if found then
     insert into public.auction_audit_logs(auction_id,action,reason)
     values(v.id,'RESERVATION_EXPIRED','Reservation deadline elapsed without confirmed deposit');
     v_count:=v_count+1;
   end if;
 end loop;
 for v in select id from public.auctions where status='ENDED' and closed_at<=clock_timestamp()-interval '1 hour' order by closed_at limit 500 loop
   update public.auctions set status='NO_SALE',updated_at=now()
   where id=v.id and status='ENDED' and closed_at<=clock_timestamp()-interval '1 hour';
   if found then
     insert into public.auction_audit_logs(auction_id,action,reason)
     values(v.id,'PURCHASE_WINDOW_EXPIRED','No confirmed deposit within 1 hour');
     v_count:=v_count+1;
   end if;
 end loop;
 return v_count;
end $$;
revoke all on function public.auction_maintenance() from public,anon,authenticated;
grant execute on function public.auction_maintenance() to service_role;
create or replace function public.auction_admin_confirm_deposit(p_deposit_id uuid,p_confirm boolean,p_reason text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare d public.auction_deposits%rowtype; a public.auctions%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only' using errcode='42501'; end if;
 select * into d from public.auction_deposits where id=p_deposit_id for update;
 if not found or d.status not in ('PENDING_VERIFICATION','PENDING') then raise exception 'Deposit not reviewable'; end if;
 select * into a from public.auctions where id=d.auction_id for update;
 if p_confirm then
   if a.status<>'RESERVED' or a.reserved_by<>d.buyer_id or a.reserved_until<now() then raise exception 'Reservation no longer valid'; end if;
   update public.auction_deposits set status='CONFIRMED',reviewed_by=auth.uid(),reviewed_at=now() where id=p_deposit_id;
   update public.auctions set status='SOLD',buyer_id=d.buyer_id,purchase_deadline=now()+interval '72 hours',updated_at=now() where id=a.id;
   update public.listings set status='sold' where id=a.listing_id and seller_id=a.seller_id;
 else
   update public.auction_deposits set status='FORFEITED',reviewed_by=auth.uid(),reviewed_at=now() where id=p_deposit_id;
   update public.auctions set status='ENDED',reserved_by=null,reserved_until=null,updated_at=now() where id=a.id;
 end if;
 insert into public.auction_audit_logs(auction_id,actor_id,action,reason,before_data,after_data)
 values(a.id,auth.uid(),case when p_confirm then 'DEPOSIT_CONFIRMED' else 'DEPOSIT_REJECTED' end,p_reason,to_jsonb(a),
        jsonb_build_object('deposit_id',p_deposit_id,'confirmed',p_confirm));
end $$;

create or replace function public.auction_complete(p_auction_id uuid,p_received boolean,p_dispute_note text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare a public.auctions%rowtype;
begin
 select * into a from public.auctions where id=p_auction_id for update;
 if not found or a.status<>'SOLD' or a.buyer_id<>auth.uid() then raise exception 'Buyer or sale state invalid' using errcode='42501'; end if;
 if not p_received then
   insert into public.auction_audit_logs(auction_id,actor_id,action,reason,before_data)
   values(a.id,auth.uid(),'DELIVERY_DISPUTE',p_dispute_note,to_jsonb(a));
   return;
 end if;
 update public.auctions set status='COMPLETED',updated_at=now() where id=a.id;
 insert into public.auction_audit_logs(auction_id,actor_id,action,before_data,after_data)
 values(a.id,auth.uid(),'BUYER_CONFIRMED_RECEIPT',to_jsonb(a),jsonb_build_object('status','COMPLETED'));
end $$;

-- Listing data cannot be altered/deleted while a live auction owns it.
create or replace function public.guard_listing_during_auction()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if exists(select 1 from public.auctions a where a.listing_id=old.id and a.status in ('PENDING','ACTIVE','ENDED','RESERVED','SOLD')) then
   if tg_op='DELETE' then raise exception 'Listing is locked by an auction'; end if;
   if new.seller_id is distinct from old.seller_id or new.title is distinct from old.title
      or new.brand is distinct from old.brand or new.price is distinct from old.price
      or new.image_urls is distinct from old.image_urls or new.description is distinct from old.description
      or new.storage is distinct from old.storage or new.ram is distinct from old.ram
      or new.city is distinct from old.city then
     raise exception 'Listing data is locked by an auction';
   end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
drop trigger if exists guard_listing_during_auction on public.listings;
create trigger guard_listing_during_auction before update or delete on public.listings
for each row execute function public.guard_listing_during_auction();

revoke all on function public.auction_create(uuid,integer,integer),
 public.auction_admin_review(uuid,boolean,text),public.auction_participate(uuid),
 public.auction_close_due(uuid),public.auction_reserve(uuid),
 public.auction_submit_manual_deposit(uuid,text,text,text,boolean),
 public.auction_admin_confirm_deposit(uuid,boolean,text),
 public.auction_complete(uuid,boolean,text) from public,anon;
grant execute on function public.auction_create(uuid,integer,integer),
 public.auction_participate(uuid),public.auction_reserve(uuid),
 public.auction_submit_manual_deposit(uuid,text,text,text,boolean),
 public.auction_complete(uuid,boolean,text) to authenticated;
grant execute on function public.auction_admin_review(uuid,boolean,text),
 public.auction_admin_confirm_deposit(uuid,boolean,text),
 public.auction_close_due(uuid) to authenticated,service_role;

comment on table public.auctions is 'PhoneK descending auction records; price is computed from participant count.';
comment on table public.auction_deposits is 'Manual deposit verification for launch; funds are not automatically transferred by this table.';

-- Idempotent maintenance entry point for pg_cron or a trusted scheduled worker.
create or replace function public.auction_maintenance()
returns integer language plpgsql security definer set search_path=''
as $$
declare v record; v_count integer:=0;
begin
 for v in select id from public.auctions where status='ACTIVE' and ends_at<=clock_timestamp() order by ends_at limit 500 loop
   perform public.auction_close_due(v.id); v_count:=v_count+1;
 end loop;
 for v in select id from public.auctions where status='RESERVED' and reserved_until<=clock_timestamp() order by reserved_until limit 500 loop
   update public.auctions set status='ENDED',reserved_by=null,reserved_until=null,updated_at=now()
   where id=v.id and status='RESERVED' and reserved_until<=clock_timestamp();
   if found then
     insert into public.auction_audit_logs(auction_id,action,reason)
     values(v.id,'RESERVATION_EXPIRED','Reservation deadline elapsed without confirmed deposit');
     v_count:=v_count+1;
   end if;
 end loop;
 for v in select id from public.auctions where status='ENDED' and closed_at<=clock_timestamp()-interval '1 hour' order by closed_at limit 500 loop
   update public.auctions set status='NO_SALE',updated_at=now()
   where id=v.id and status='ENDED' and closed_at<=clock_timestamp()-interval '1 hour';
   if found then
     insert into public.auction_audit_logs(auction_id,action,reason)
     values(v.id,'PURCHASE_WINDOW_EXPIRED','No confirmed deposit within 1 hour');
     v_count:=v_count+1;
   end if;
 end loop;
 return v_count;
end $$;
revoke all on function public.auction_maintenance() from public,anon,authenticated;
grant execute on function public.auction_maintenance() to service_role;
