-- PhoneK: reassert the server-side admin identity contract.
--
-- Earlier migrations briefly derived admin access from a hardcoded email.
-- 20260914122305 removed that fallback. This migration re-creates the clean
-- definition so it remains authoritative regardless of later ordering, and
-- adds a service-role-only helper for granting/revoking the flag.

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select p.is_admin = true from public.profiles p where p.id = auth.uid()),
    false
  )
  or coalesce((auth.jwt() -> 'app_metadata' ->> 'role'), '') = 'admin';
$$;

revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

create or replace function public.set_admin_role(p_user_id uuid, p_enabled boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Server-side only: never callable by an end user, including an admin.
  if auth.uid() is not null then
    raise exception 'set_admin_role is server-side only' using errcode = '42501';
  end if;

  update public.profiles
  set is_admin = p_enabled
  where id = p_user_id;

  if not found then
    raise exception 'Profile not found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_admin_role(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.set_admin_role(uuid, boolean) to service_role;

comment on function public.set_admin_role(uuid, boolean) is
  'Service-role-only helper to grant or revoke the profiles.is_admin flag.';
