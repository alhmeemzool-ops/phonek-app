-- PhoneK: atomic OTP verification.
--
-- Verification used to read attempts, compare the hash in application code and
-- then write attempts back. Concurrent requests could all read the same value
-- and exceed max_attempts. This function locks the challenge row, consumes it
-- exactly once and increments attempts atomically.
--
-- p_legacy_code_hash accepts the previous SHA-256 format so codes issued before
-- this migration (max 5 minutes) still work. Remove it after the transition.

create index if not exists phone_otp_phone_unconsumed_idx
  on public.phone_otp_challenges (phone_e164, created_at desc)
  where consumed_at is null;

create or replace function public.verify_otp_challenge(
  p_phone text,
  p_code_hash text,
  p_legacy_code_hash text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  challenge public.phone_otp_challenges%rowtype;
begin
  select * into challenge
  from public.phone_otp_challenges
  where phone_e164 = p_phone
    and consumed_at is null
  order by created_at desc
  limit 1
  for update;

  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;

  if challenge.expires_at <= now() then
    update public.phone_otp_challenges
    set consumed_at = now()
    where id = challenge.id;
    return jsonb_build_object('status', 'expired');
  end if;

  if challenge.attempts >= challenge.max_attempts then
    return jsonb_build_object('status', 'too_many_attempts');
  end if;

  if challenge.code_hash = p_code_hash
     or (p_legacy_code_hash is not null and challenge.code_hash = p_legacy_code_hash) then
    update public.phone_otp_challenges
    set consumed_at = now(),
        attempts = attempts + 1
    where id = challenge.id;
    return jsonb_build_object('status', 'ok');
  end if;

  update public.phone_otp_challenges
  set attempts = attempts + 1
  where id = challenge.id;

  return jsonb_build_object(
    'status', 'mismatch',
    'attempts', challenge.attempts + 1,
    'max_attempts', challenge.max_attempts
  );
end;
$$;

revoke all on function public.verify_otp_challenge(text, text, text)
  from public, anon, authenticated;
grant execute on function public.verify_otp_challenge(text, text, text)
  to service_role;

comment on function public.verify_otp_challenge(text, text, text) is
  'Atomically consumes an OTP challenge and enforces max_attempts under concurrency.';
