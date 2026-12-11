-- PhoneK: explicit listing status transitions and moderation guard.
--
-- Sellers may retire, freeze or relist their own listings, but they can never
-- approve, reject, feature or transfer a listing. Editing the content of an
-- approved listing sends it back to review, so approval cannot be bypassed by
-- editing after moderation.

create or replace function public.protect_listing_moderation_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  content_changed boolean;
begin
  -- Admins and server-side jobs keep full control.
  if public.is_admin()
     or auth.role() = 'service_role'
     or (auth.uid() is null and auth.role() is null) then
    return new;
  end if;
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    if coalesce(new.is_featured, false)
       or coalesce(new.view_count, 0) <> 0
       or new.reviewed_at is not null
       or new.reviewed_by is not null
       or new.rejection_reason is not null
       or coalesce(new.status, 'pending_review') <> 'pending_review' then
      raise exception 'New listings must be submitted for review' using errcode = '42501';
    end if;
    return new;
  end if;

  if new.seller_id is distinct from old.seller_id then
    raise exception 'Listing ownership cannot be changed' using errcode = '42501';
  end if;

  if new.is_featured is distinct from old.is_featured then
    raise exception 'Featured listings are admin-only' using errcode = '42501';
  end if;

  content_changed :=
       new.title is distinct from old.title
    or new.brand is distinct from old.brand
    or new.price is distinct from old.price
    or new.description is distinct from old.description
    or new.image_urls is distinct from old.image_urls
    or new.condition is distinct from old.condition
    or new.storage is distinct from old.storage
    or new.ram is distinct from old.ram
    or new.city is distinct from old.city
    or new.damage_notes is distinct from old.damage_notes
    or new.battery_health_percent is distinct from old.battery_health_percent
    or new.old_price is distinct from old.old_price
    or new.price_is_negotiable is distinct from old.price_is_negotiable
    or new.price_on_call is distinct from old.price_on_call
    or new.has_box is distinct from old.has_box
    or new.has_charger is distinct from old.has_charger
    or new.has_invoice is distinct from old.has_invoice
    or new.has_earphones is distinct from old.has_earphones
    or new.warranty is distinct from old.warranty
    or new.accepts_swap is distinct from old.accepts_swap
    or new.offer_discount_percent is distinct from old.offer_discount_percent;

  if new.status is distinct from old.status then
    if content_changed and new.status <> 'pending_review' then
      raise exception 'Content edits must return the listing to review'
        using errcode = '42501';
    end if;
    if new.status = 'pending_review' then
      if old.status not in ('active', 'rejected', 'expired', 'sold') then
        raise exception 'Invalid listing status transition' using errcode = '42501';
      end if;
      -- A new review request clears the previous moderation outcome.
      new.rejection_reason := null;
      new.reviewed_at := null;
      new.reviewed_by := null;
    else
      if new.reviewed_at is distinct from old.reviewed_at
         or new.reviewed_by is distinct from old.reviewed_by
         or new.rejection_reason is distinct from old.rejection_reason then
        raise exception 'Only an approved admin can moderate listings' using errcode = '42501';
      end if;

      if new.status = 'expired' then
        -- Sellers may always retire their own listing.
        null;
      elsif new.status = 'frozen' then
        if old.status <> 'active' then
          raise exception 'Invalid listing status transition' using errcode = '42501';
        end if;
      elsif new.status = 'sold' then
        if old.status <> 'active' then
          raise exception 'Invalid listing status transition' using errcode = '42501';
        end if;
      elsif new.status = 'active' then
        -- Only a seller-frozen listing (no rejection reason) may be unfrozen.
        if not (old.status = 'frozen' and old.rejection_reason is null) then
          raise exception 'Only an admin can approve a listing' using errcode = '42501';
        end if;
      else
        raise exception 'Invalid listing status transition' using errcode = '42501';
      end if;
    end if;
    return new;
  end if;

  if new.reviewed_at is distinct from old.reviewed_at
     or new.reviewed_by is distinct from old.reviewed_by
     or new.rejection_reason is distinct from old.rejection_reason then
    raise exception 'Only an approved admin can moderate listings' using errcode = '42501';
  end if;

  if content_changed then
    if old.status = 'active' or old.status = 'rejected' then
      new.status := 'pending_review';
      new.rejection_reason := null;
      new.reviewed_at := null;
      new.reviewed_by := null;
    elsif old.status <> 'pending_review' then
      raise exception 'Cannot edit a listing in status %', old.status using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_listing_moderation_fields() from public, anon, authenticated;
grant execute on function public.protect_listing_moderation_fields() to postgres, service_role;

drop trigger if exists protect_listing_moderation_fields on public.listings;
create trigger protect_listing_moderation_fields
before insert or update on public.listings
for each row execute function public.protect_listing_moderation_fields();

-- Normalize the status check so the explicit rejected state is accepted.
-- Only constraints that actually reference the status column are replaced.
do $$
declare
  r record;
begin
  for r in
    select c.conname
    from pg_constraint c
    where c.conrelid = 'public.listings'::regclass
      and c.contype = 'c'
      and c.conkey @> array[
        (select a.attnum from pg_attribute a
         where a.attrelid = 'public.listings'::regclass and a.attname = 'status')
      ]
  loop
    execute format('alter table public.listings drop constraint %I', r.conname);
  end loop;
end;
$$;

-- Existing admin rejections were stored as frozen + rejection_reason.
update public.listings
set status = 'rejected'
where status = 'frozen' and rejection_reason is not null;

alter table public.listings
  add constraint listings_status_check
  check (status in ('pending_review', 'active', 'frozen', 'rejected', 'sold', 'expired'));

comment on function public.protect_listing_moderation_fields() is
  'Enforces listing status transitions and blocks non-admin moderation changes.';
