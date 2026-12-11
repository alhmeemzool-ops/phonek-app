-- PhoneK round 2: approving a shop application must also provision the shop.
--
-- The admin review screen only updated the application row, so an approved
-- applicant stayed is_shop=false and never received the merchant dashboard.
-- These AFTER triggers keep the application and profile state in one transaction.

create or replace function public.provision_approved_shop()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() and auth.uid() is not null then
    raise exception 'Only an admin can approve a shop' using errcode = '42501';
  end if;

  if new.verification_status is not distinct from old.verification_status then
    return new;
  end if;

  if new.verification_status = 'approved' then
    update public.profiles
       set is_shop = true,
           is_verified_store = true,
           shop_verification_status = 'approved'
     where id = new.user_id;
  elsif new.verification_status = 'rejected' then
    update public.profiles
       set shop_verification_status = 'rejected'
     where id = new.user_id;
  end if;

  return new;
end;
$$;

revoke all on function public.provision_approved_shop() from public, anon, authenticated;
grant execute on function public.provision_approved_shop() to postgres, service_role;

drop trigger if exists provision_approved_shop on public.shop_applications;
create trigger provision_approved_shop
after update of verification_status on public.shop_applications
for each row execute function public.provision_approved_shop();

create or replace function public.provision_approved_shop_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() and auth.uid() is not null then
    raise exception 'Only an admin can approve a shop' using errcode = '42501';
  end if;

  if new.status is not distinct from old.status then
    return new;
  end if;

  if new.status = 'approved' then
    update public.profiles
       set is_shop = true,
           is_verified_store = true,
           shop_verification_status = 'approved'
     where id = new.user_id;
  elsif new.status = 'rejected' then
    update public.profiles
       set shop_verification_status = 'rejected'
     where id = new.user_id;
  end if;

  return new;
end;
$$;

revoke all on function public.provision_approved_shop_request() from public, anon, authenticated;
grant execute on function public.provision_approved_shop_request() to postgres, service_role;

drop trigger if exists provision_approved_shop_request on public.shop_verification_requests;
create trigger provision_approved_shop_request
after update of status on public.shop_verification_requests
for each row execute function public.provision_approved_shop_request();

notify pgrst, 'reload schema';
