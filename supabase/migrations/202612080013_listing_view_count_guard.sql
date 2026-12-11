-- PhoneK round 2: view counts are server-managed.
--
-- Sellers could previously update view_count on their own listing and inflate
-- the number shown to buyers. The view RPC runs as a non-seller, so it remains
-- allowed; only the seller's direct write is rejected.

create or replace function public.protect_listing_view_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.is_admin() or auth.uid() is null then
    return new;
  end if;

  if new.view_count is distinct from old.view_count
     and auth.uid() = old.seller_id then
    raise exception 'View counts are server-managed' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.protect_listing_view_count() from public, anon, authenticated;
grant execute on function public.protect_listing_view_count() to postgres, service_role;

drop trigger if exists protect_listing_view_count on public.listings;
create trigger protect_listing_view_count
before update of view_count on public.listings
for each row execute function public.protect_listing_view_count();
