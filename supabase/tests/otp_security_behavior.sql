\set ON_ERROR_STOP on

-- Atomic quota: the first request is allowed, the next is blocked.
select case when public.consume_otp_ip_quota(repeat('a', 64), 3600, 1)
  then 1 else 1/0 end;
select case when not public.consume_otp_ip_quota(repeat('a', 64), 3600, 1)
  then 1 else 1/0 end;

-- A new window resets the counter.
select pg_sleep(1.1);
select case when public.consume_otp_ip_quota(repeat('a', 64), 1, 1)
  then 1 else 1/0 end;

-- Wrong attempts increment atomically; the final allowed miss locks the challenge.
insert into public.phone_otp_challenges
  (phone_e164, code_hash, purpose, attempts, max_attempts, expires_at)
values
  ('+249900000001', repeat('a', 64), 'login', 0, 2, now() + interval '5 minutes')
returning id as wrong_challenge_id \gset

select case when public.verify_phone_otp_attempt(
  :'wrong_challenge_id'::uuid, repeat('b', 64)
) = 'invalid' then 1 else 1/0 end;
select case when public.verify_phone_otp_attempt(
  :'wrong_challenge_id'::uuid, repeat('b', 64)
) = 'locked' then 1 else 1/0 end;
select case when public.verify_phone_otp_attempt(
  :'wrong_challenge_id'::uuid, repeat('a', 64)
) = 'expired_or_consumed' then 1 else 1/0 end;

-- A correct OTP can be consumed once only.
insert into public.phone_otp_challenges
  (phone_e164, code_hash, purpose, attempts, max_attempts, expires_at)
values
  ('+249900000002', repeat('c', 64), 'login', 0, 5, now() + interval '5 minutes')
returning id as valid_challenge_id \gset

select case when public.verify_phone_otp_attempt(
  :'valid_challenge_id'::uuid, repeat('c', 64)
) = 'verified' then 1 else 1/0 end;
select case when public.verify_phone_otp_attempt(
  :'valid_challenge_id'::uuid, repeat('c', 64)
) = 'expired_or_consumed' then 1 else 1/0 end;

-- No direct table or RPC access for client roles.
select case when not has_table_privilege('anon', 'public.phone_otp_challenges', 'SELECT')
  then 1 else 1/0 end;
select case when not has_function_privilege('anon',
  'public.verify_phone_otp_attempt(uuid,text)', 'EXECUTE')
  then 1 else 1/0 end;
select case when has_function_privilege('service_role',
  'public.verify_phone_otp_attempt(uuid,text)', 'EXECUTE')
  then 1 else 1/0 end;
