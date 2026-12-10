-- PhoneK OTP hardening: atomic quotas and single-use verification.
-- Apply after 004_phone_otp.sql. No client role receives execute access.

create or replace function public.consume_otp_ip_quota(
  p_key_hash text,
  p_window_seconds integer default 3600,
  p_max_requests integer default 10
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_now timestamptz := pg_catalog.now();
  v_count integer;
begin
  if p_key_hash is null or p_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'Invalid quota key' using errcode = '22023';
  end if;
  if p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 86400 then
    raise exception 'Invalid quota window' using errcode = '22023';
  end if;
  if p_max_requests is null or p_max_requests < 1 or p_max_requests > 1000 then
    raise exception 'Invalid quota maximum' using errcode = '22023';
  end if;

  insert into public.phone_otp_rate_limits as current_limit
    (key_hash, window_started_at, request_count)
  values
    (p_key_hash, v_now, 1)
  on conflict (key_hash) do update
    set window_started_at = case
          when current_limit.window_started_at <=
               v_now - pg_catalog.make_interval(secs => p_window_seconds)
          then v_now
          else current_limit.window_started_at
        end,
        request_count = case
          when current_limit.window_started_at <=
               v_now - pg_catalog.make_interval(secs => p_window_seconds)
          then 1
          when current_limit.request_count < p_max_requests
          then current_limit.request_count + 1
          else current_limit.request_count
        end
  returning request_count into v_count;

  return v_count <= p_max_requests;
end;
$$;

create or replace function public.verify_phone_otp_attempt(
  p_challenge_id uuid,
  p_candidate_hash text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_now timestamptz := pg_catalog.now();
  v_status text;
begin
  if p_challenge_id is null
     or p_candidate_hash is null
     or p_candidate_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'Invalid OTP verification input' using errcode = '22023';
  end if;

  update public.phone_otp_challenges
  set attempts = attempts + 1,
      consumed_at = case
        when code_hash = p_candidate_hash or attempts + 1 >= max_attempts
        then v_now
        else consumed_at
      end
  where id = p_challenge_id
    and consumed_at is null
    and expires_at > v_now
    and attempts < max_attempts
  returning case
    when code_hash = p_candidate_hash then 'verified'
    when attempts >= max_attempts then 'locked'
    else 'invalid'
  end into v_status;

  if not found then
    return 'expired_or_consumed';
  end if;

  return v_status;
end;
$$;

revoke all on function public.consume_otp_ip_quota(text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_otp_ip_quota(text, integer, integer) to service_role;

revoke all on function public.verify_phone_otp_attempt(uuid, text) from public, anon, authenticated;
grant execute on function public.verify_phone_otp_attempt(uuid, text) to service_role;

comment on function public.consume_otp_ip_quota(text, integer, integer)
  is 'Atomic shared quota counter for OTP IP and phone hashes; service-role only.';
comment on function public.verify_phone_otp_attempt(uuid, text)
  is 'Atomically increments attempts and consumes a valid OTP exactly once; service-role only.';
