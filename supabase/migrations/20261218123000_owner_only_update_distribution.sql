-- Owner-controlled update distribution for PhoneK.
-- The current admin account is selected from the protected profiles table;
-- no user-supplied UUID is embedded in this migration.
create table if not exists public.app_update_policy (
  singleton boolean primary key default true check (singleton = true),
  mode text not null default 'private'
    check (mode in ('private', 'public')),
  owner_user_id uuid not null references auth.users(id) on delete restrict,
  owner_device_id text,
  updated_at timestamptz not null default now(),
  constraint app_update_policy_device_id_length
    check (owner_device_id is null or length(owner_device_id) between 32 and 128)
);

insert into public.app_update_policy (singleton, mode, owner_user_id)
select true, 'private', p.id
from public.profiles p
where p.is_admin = true
order by p.created_at asc
limit 1
on conflict (singleton) do nothing;

do $$
begin
  if not exists (select 1 from public.app_update_policy where singleton = true) then
    raise exception 'PhoneK update policy requires one configured admin profile';
  end if;
end;
$$;

alter table public.app_update_policy enable row level security;

revoke all on table public.app_update_policy from anon, authenticated;
grant select on table public.app_update_policy to anon, authenticated;
grant update (mode, owner_device_id, updated_at)
  on table public.app_update_policy to authenticated;

drop policy if exists app_update_policy_read on public.app_update_policy;
create policy app_update_policy_read
  on public.app_update_policy
  for select
  to anon, authenticated
  using (true);

drop policy if exists app_update_policy_owner_update on public.app_update_policy;
create policy app_update_policy_owner_update
  on public.app_update_policy
  for update
  to authenticated
  using (
    auth.uid() = owner_user_id
    and public.is_admin()
  )
  with check (
    auth.uid() = owner_user_id
    and public.is_admin()
  );

revoke insert, delete on table public.app_update_policy from anon, authenticated;
