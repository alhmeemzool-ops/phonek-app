-- PhoneK round 2: one FCM token belongs to one account.
--
-- Without this, a shared device kept the previous account's token enabled and
-- the new account could receive the previous user's chat notifications.

-- Keep the most recently updated row for each token before enforcing uniqueness.
delete from public.push_tokens a
using public.push_tokens b
where a.token = b.token
  and a.user_id <> b.user_id
  and (a.updated_at, a.id) < (b.updated_at, b.id);

create unique index if not exists push_tokens_token_unique
  on public.push_tokens(token);

create or replace function public.claim_push_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  tok text := btrim(coalesce(p_token, ''));
begin
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if length(tok) < 10 or length(tok) > 4096 then
    raise exception 'Invalid push token' using errcode = '22023';
  end if;
  if p_platform not in ('android', 'ios', 'web') then
    raise exception 'Invalid platform' using errcode = '22023';
  end if;

  insert into public.push_tokens(user_id, token, platform, enabled, updated_at, last_seen_at)
  values (uid, tok, p_platform, true, now(), now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        enabled = true,
        updated_at = now(),
        last_seen_at = now();
end;
$$;

revoke all on function public.claim_push_token(text, text) from public, anon;
grant execute on function public.claim_push_token(text, text) to authenticated;

create or replace function public.release_push_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  tok text := btrim(coalesce(p_token, ''));
begin
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  update public.push_tokens
     set enabled = false, updated_at = now()
   where user_id = uid and token = tok;
end;
$$;

revoke all on function public.release_push_token(text) from public, anon;
grant execute on function public.release_push_token(text) to authenticated;

notify pgrst, 'reload schema';
