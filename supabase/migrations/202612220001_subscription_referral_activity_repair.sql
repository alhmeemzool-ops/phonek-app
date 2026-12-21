-- Repair subscription uploads, harden referral redemption, and provide a unified admin activity trail.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('subscription-proofs','subscription-proofs',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists subscription_proof_upload on storage.objects;
create policy subscription_proof_upload on storage.objects for insert to authenticated
with check(bucket_id='subscription-proofs' and (storage.foldername(name))[1]=(select auth.uid()::text));
drop policy if exists subscription_proof_read on storage.objects;
create policy subscription_proof_read on storage.objects for select to authenticated
using(bucket_id='subscription-proofs' and ((storage.foldername(name))[1]=(select auth.uid()::text) or public.is_admin()));

create table if not exists public.app_activity_events(
 id bigint generated always as identity primary key,
 user_id uuid references auth.users(id) on delete set null,
 event_type text not null,
 entity_type text,
 entity_id text,
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
create index if not exists app_activity_events_created_idx on public.app_activity_events(created_at desc);
create index if not exists app_activity_events_user_idx on public.app_activity_events(user_id,created_at desc);
alter table public.app_activity_events enable row level security;
drop policy if exists app_activity_events_admin_read on public.app_activity_events;
create policy app_activity_events_admin_read on public.app_activity_events for select to authenticated using(public.is_admin());
revoke all on public.app_activity_events from anon,authenticated;
grant select on public.app_activity_events to authenticated;
grant usage,select on sequence public.app_activity_events_id_seq to service_role;

create or replace function public.log_listing_created_activity()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 insert into public.app_activity_events(user_id,event_type,entity_type,entity_id,details)
 values(new.seller_id,'listing_created','listing',new.id::text,
 jsonb_build_object('title',new.title,'status',new.status,'created_at',new.created_at));
 return new;
end $$;
revoke all on function public.log_listing_created_activity() from public,anon,authenticated;
drop trigger if exists log_listing_created_activity on public.listings;
create trigger log_listing_created_activity after insert on public.listings
for each row execute function public.log_listing_created_activity();

create or replace function public.redeem_invite_code(p_code text)
returns void language plpgsql security definer set search_path=''
as $$
declare inviter uuid; invitee uuid:=auth.uid(); normalized text:=upper(regexp_replace(coalesce(p_code,''),'[^A-Za-z0-9]','','g'));
begin
 if invitee is null then raise exception 'يجب تسجيل الدخول أولاً' using errcode='28000'; end if;
 if length(normalized)<4 or length(normalized)>32 then raise exception 'أدخل كود دعوة صحيحاً' using errcode='22023'; end if;
 select user_id into inviter from public.invite_codes where upper(code)=normalized;
 if inviter is null then raise exception 'الكود غير موجود أو غير صحيح' using errcode='22023'; end if;
 if inviter=invitee then raise exception 'ما ممكن تستخدم كود دعوتك الشخصي' using errcode='22023'; end if;
 if exists(select 1 from public.referrals where invitee_id=invitee) then raise exception 'سبق واستخدمت كود دعوة' using errcode='23505'; end if;
 insert into public.referrals(invitee_id,inviter_id) values(invitee,inviter);
 insert into public.feature_credits(user_id,days_available) values(inviter,1)
 on conflict(user_id) do update set days_available=public.feature_credits.days_available+1;
 insert into public.feature_credits(user_id,days_available) values(invitee,0) on conflict(user_id) do nothing;
 insert into public.app_activity_events(user_id,event_type,entity_type,entity_id,details)
 values(invitee,'referral_redeemed','referral',inviter::text,jsonb_build_object('inviter_id',inviter));
end $$;
revoke all on function public.redeem_invite_code(text) from public,anon;
grant execute on function public.redeem_invite_code(text) to authenticated;

notify pgrst,'reload schema';
