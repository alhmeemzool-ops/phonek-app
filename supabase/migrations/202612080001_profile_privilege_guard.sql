-- PhoneK: enforce least privilege on public.profiles.
--
-- The previous shop-owner update policy allowed any column of the owner's row
-- to change, including is_admin. This migration keeps presentation edits
-- working while making authorization/verification fields admin-only.
--
-- service_role and server-side jobs (no end-user JWT) are allowed to write, so
-- badge/verification jobs keep working.

create or replace function public.protect_profile_privileges()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.is_admin() then
    return new;
  end if;

  -- Only trusted server contexts bypass end-user checks. An anonymous
  -- request has no user id too, but must never receive this bypass.
  if auth.role() = 'service_role'
     or (auth.uid() is null and auth.role() is null) then
    return new;
  end if;
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    if coalesce(new.is_admin, false)
       or coalesce(new.is_shop, false)
       or coalesce(new.is_verified_store, false)
       or coalesce(new.shop_verification_status, 'none') not in ('none', 'pending') then
      raise exception 'Privileged profile fields are admin-only' using errcode = '42501';
    end if;
    return new;
  end if;

  if new.is_admin is distinct from old.is_admin
     or new.is_shop is distinct from old.is_shop
     or new.is_verified_store is distinct from old.is_verified_store
     or new.shop_verification_status is distinct from old.shop_verification_status then
    raise exception 'Privileged profile fields are admin-only' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.protect_profile_privileges() from public, anon, authenticated;
grant execute on function public.protect_profile_privileges() to postgres, service_role;

-- Keep the historical function name working for triggers that still reference
-- it, then attach exactly one canonical trigger.
create or replace function public.protect_shop_verification_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.protect_profile_privileges();
end;
$$;

revoke all on function public.protect_shop_verification_fields() from public, anon, authenticated;
grant execute on function public.protect_shop_verification_fields() to postgres, service_role;

do $$
declare
  r record;
begin
  for r in
    select t.tgname
    from pg_trigger t
    join pg_proc p on p.oid = t.tgfoid
    where t.tgrelid = 'public.profiles'::regclass
      and not t.tgisinternal
      and p.proname in ('protect_shop_verification_fields', 'protect_profile_privileges')
  loop
    execute format('drop trigger %I on public.profiles', r.tgname);
  end loop;
end;
$$;

drop trigger if exists protect_profile_privileges on public.profiles;
create trigger protect_profile_privileges
before insert or update on public.profiles
for each row execute function public.protect_profile_privileges();

comment on function public.protect_profile_privileges() is
  'Blocks non-admin changes to is_admin, is_shop, is_verified_store and shop_verification_status.';
