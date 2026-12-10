-- PhoneK round 2: close self-service moderation and cross-tenant authorization gaps.
--
-- These guards are additive and idempotent. They run after the round 1
-- migrations and assume the feature tables from 202610050001/202610100001.

-- ---------------------------------------------------------------------------
-- Public shop profile view leaked phone/whatsapp to anon. The app reads
-- public_seller_cards and get_seller_contact instead, so drop the view.
-- ---------------------------------------------------------------------------
drop view if exists public.public_shop_profiles;

-- ---------------------------------------------------------------------------
-- Shop subscriptions: a shop may only submit a pending request. Activation,
-- dates and reviewer fields belong to an admin. Proof/document paths must stay
-- inside the caller's storage folder.
-- ---------------------------------------------------------------------------
create or replace function public.protect_shop_subscription_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.shop_id := uid;
    new.status := 'pending';
    new.requested_at := now();
    new.starts_at := null;
    new.ends_at := null;
    new.reviewed_by := null;

    if new.payment_proof_path is not null
       and new.payment_proof_path not like uid::text || '/%' then
      raise exception 'Invalid payment proof path' using errcode = '42501';
    end if;
    if new.document_path is not null
       and new.document_path not like uid::text || '/%' then
      raise exception 'Invalid document path' using errcode = '42501';
    end if;
    return new;
  end if;

  if new.shop_id is distinct from old.shop_id
     or new.status is distinct from old.status
     or new.starts_at is distinct from old.starts_at
     or new.ends_at is distinct from old.ends_at
     or new.reviewed_by is distinct from old.reviewed_by then
    raise exception 'Only an admin can change subscription moderation fields'
      using errcode = '42501';
  end if;

  if new.payment_proof_path is distinct from old.payment_proof_path
     and new.payment_proof_path is not null
     and new.payment_proof_path not like uid::text || '/%' then
    raise exception 'Invalid payment proof path' using errcode = '42501';
  end if;
  if new.document_path is distinct from old.document_path
     and new.document_path is not null
     and new.document_path not like uid::text || '/%' then
    raise exception 'Invalid document path' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.protect_shop_subscription_fields() from public, anon, authenticated;
grant execute on function public.protect_shop_subscription_fields() to postgres, service_role;

drop trigger if exists protect_shop_subscription_fields on public.shop_subscriptions;
create trigger protect_shop_subscription_fields
before insert or update on public.shop_subscriptions
for each row execute function public.protect_shop_subscription_fields();

-- ---------------------------------------------------------------------------
-- Accessories: sellers submit pending items; only admins approve/reject.
-- ---------------------------------------------------------------------------
create or replace function public.protect_accessory_moderation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.seller_id := uid;
    new.status := 'pending_review';
    return new;
  end if;

  if new.seller_id is distinct from old.seller_id then
    raise exception 'Cannot transfer accessory ownership' using errcode = '42501';
  end if;
  if new.status is distinct from old.status and new.status <> 'pending_review' then
    raise exception 'Only an admin can approve or reject accessories' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_accessory_moderation() from public, anon, authenticated;
grant execute on function public.protect_accessory_moderation() to postgres, service_role;

drop trigger if exists protect_accessory_moderation on public.accessories;
create trigger protect_accessory_moderation
before insert or update on public.accessories
for each row execute function public.protect_accessory_moderation();

-- ---------------------------------------------------------------------------
-- Reports: users submit open reports. Status/admin notes/reviewer fields are
-- admin-only, and reporters no longer read internal admin notes.
-- ---------------------------------------------------------------------------
create or replace function public.protect_report_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.reporter_id := uid;
    new.status := 'open';
    new.admin_note := null;
    new.reviewed_by := null;
    new.reviewed_at := null;
    return new;
  end if;

  if new.reporter_id is distinct from old.reporter_id
     or new.status is distinct from old.status
     or new.admin_note is distinct from old.admin_note
     or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at then
    raise exception 'Only an admin can moderate reports' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_report_fields() from public, anon, authenticated;
grant execute on function public.protect_report_fields() to postgres, service_role;

drop trigger if exists protect_report_fields on public.reports;
create trigger protect_report_fields
before insert or update on public.reports
for each row execute function public.protect_report_fields();

drop policy if exists reports_read_own on public.reports;
drop policy if exists reports_admin_read on public.reports;
create policy reports_admin_read
on public.reports for select to authenticated
using (public.is_admin());

-- ---------------------------------------------------------------------------
-- Shop applications: the applicant may submit contact/KYC media, but the
-- verification state is decided by an admin.
-- ---------------------------------------------------------------------------
create or replace function public.protect_shop_application_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.user_id := uid;
    new.verification_status := 'pending';
    new.liveness_status := 'pending_provider';
    new.identity_match_status := 'pending_provider';
    new.kyc_result := 'pending';
    new.kyc_verified_at := null;
    new.reviewer_id := null;
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.rejection_reason := null;
    return new;
  end if;

  if new.user_id is distinct from old.user_id
     or new.verification_status is distinct from old.verification_status
     or new.liveness_status is distinct from old.liveness_status
     or new.identity_match_status is distinct from old.identity_match_status
     or new.kyc_result is distinct from old.kyc_result
     or new.kyc_verified_at is distinct from old.kyc_verified_at
     or new.reviewer_id is distinct from old.reviewer_id
     or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at
     or new.rejection_reason is distinct from old.rejection_reason then
    raise exception 'Only an admin can change shop application verification fields'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_shop_application_fields() from public, anon, authenticated;
grant execute on function public.protect_shop_application_fields() to postgres, service_role;

drop trigger if exists protect_shop_application_fields on public.shop_applications;
create trigger protect_shop_application_fields
before insert or update on public.shop_applications
for each row execute function public.protect_shop_application_fields();

-- ---------------------------------------------------------------------------
-- Live shop_verification_requests: same rule, but written schema-agnostically
-- because the live table may contain additional moderation columns.
-- ---------------------------------------------------------------------------
create or replace function public.protect_shop_verification_request_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new := jsonb_populate_record(new, jsonb_build_object(
      'user_id', uid,
      'status', 'pending',
      'reviewed_by', null,
      'reviewed_at', null,
      'rejection_reason', null,
      'verification_status', 'pending',
      'liveness_status', 'pending_provider',
      'identity_match_status', 'pending_provider',
      'kyc_result', 'pending',
      'kyc_verified_at', null,
      'reviewer_id', null
    ));
    return new;
  end if;

  if (to_jsonb(new) -> 'user_id') is distinct from (to_jsonb(old) -> 'user_id')
     or (to_jsonb(new) -> 'status') is distinct from (to_jsonb(old) -> 'status')
     or (to_jsonb(new) -> 'reviewed_by') is distinct from (to_jsonb(old) -> 'reviewed_by')
     or (to_jsonb(new) -> 'reviewed_at') is distinct from (to_jsonb(old) -> 'reviewed_at')
     or (to_jsonb(new) -> 'rejection_reason') is distinct from (to_jsonb(old) -> 'rejection_reason')
     or (to_jsonb(new) -> 'verification_status') is distinct from (to_jsonb(old) -> 'verification_status')
     or (to_jsonb(new) -> 'kyc_result') is distinct from (to_jsonb(old) -> 'kyc_result')
     or (to_jsonb(new) -> 'reviewer_id') is distinct from (to_jsonb(old) -> 'reviewer_id') then
    raise exception 'Only an approved admin can change shop verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_shop_verification_request_fields() from public, anon, authenticated;
grant execute on function public.protect_shop_verification_request_fields() to postgres, service_role;

drop trigger if exists protect_shop_verification_request_fields on public.shop_verification_requests;
create trigger protect_shop_verification_request_fields
before insert or update on public.shop_verification_requests
for each row execute function public.protect_shop_verification_request_fields();

-- ---------------------------------------------------------------------------
-- Catalog suggestions: anon may submit, but cannot attribute a suggestion to
-- another user.
-- ---------------------------------------------------------------------------
drop policy if exists "catalog suggestions insert" on public.phone_catalog_suggestions;
create policy "catalog suggestions insert"
on public.phone_catalog_suggestions
for insert to anon, authenticated
with check (
  length(coalesce(brand, '')) between 1 and 80
  and (model is null or length(model) between 1 and 160)
  and status = 'pending'
  and (suggested_by is null or suggested_by = auth.uid())
);

-- ---------------------------------------------------------------------------
-- Feature credit spend must be atomic to prevent double-spending under
-- concurrent requests.
-- ---------------------------------------------------------------------------
create or replace function public.use_feature_credit(p_listing_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  remaining integer;
begin
  if not exists (
    select 1 from public.listings
    where id = p_listing_id and seller_id = auth.uid() and status = 'active'
  ) then
    raise exception 'الإعلان غير متاح';
  end if;

  update public.feature_credits
     set days_available = days_available - 1
   where user_id = auth.uid() and days_available >= 1
   returning days_available into remaining;

  if not found then
    raise exception 'لا يوجد رصيد تمييز';
  end if;

  insert into public.listing_boosts(listing_id, starts_at, ends_at)
  values (p_listing_id, now(), now() + interval '24 hours');
end;
$$;

revoke all on function public.use_feature_credit(uuid) from public, anon;
grant execute on function public.use_feature_credit(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Storage buckets used by the merchant flow must exist with safe limits.
-- ---------------------------------------------------------------------------
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values
  ('listing-images', 'listing-images', true, 3145728,
   array['image/jpeg', 'image/png', 'image/webp']),
  ('verification-documents', 'verification-documents', false, 15728640,
   array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

notify pgrst, 'reload schema';
