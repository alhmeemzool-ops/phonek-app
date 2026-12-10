\set ON_ERROR_STOP on

-- Atomic quota: first request is allowed, second is blocked.
DO $$
BEGIN
  IF NOT public.consume_otp_ip_quota(repeat('a', 64), 3600, 1) THEN
    RAISE EXCEPTION 'first quota request should be allowed';
  END IF;
  IF public.consume_otp_ip_quota(repeat('a', 64), 3600, 1) THEN
    RAISE EXCEPTION 'second quota request should be blocked';
  END IF;
END;
$$;

-- A new window resets the counter.
SELECT pg_sleep(1.1);
DO $$
BEGIN
  IF NOT public.consume_otp_ip_quota(repeat('a', 64), 1, 1) THEN
    RAISE EXCEPTION 'quota should reset after its window';
  END IF;
END;
$$;

-- Wrong attempts increment atomically; the final allowed miss locks the challenge.
INSERT INTO public.phone_otp_challenges
  (id, phone_e164, code_hash, purpose, attempts, max_attempts, expires_at)
VALUES
  ('00000000-0000-0000-0000-000000000001', '+249900000001', repeat('a', 64), 'login', 0, 2, now() + interval '5 minutes');

DO $$
BEGIN
  IF public.verify_phone_otp_attempt('00000000-0000-0000-0000-000000000001', repeat('b', 64)) <> 'invalid' THEN
    RAISE EXCEPTION 'first wrong OTP should be invalid';
  END IF;
  IF public.verify_phone_otp_attempt('00000000-0000-0000-0000-000000000001', repeat('b', 64)) <> 'locked' THEN
    RAISE EXCEPTION 'final wrong OTP should lock the challenge';
  END IF;
  IF public.verify_phone_otp_attempt('00000000-0000-0000-0000-000000000001', repeat('a', 64)) <> 'expired_or_consumed' THEN
    RAISE EXCEPTION 'locked OTP must not be reusable';
  END IF;
END;
$$;

-- A correct OTP can be consumed once only.
INSERT INTO public.phone_otp_challenges
  (id, phone_e164, code_hash, purpose, attempts, max_attempts, expires_at)
VALUES
  ('00000000-0000-0000-0000-000000000002', '+249900000002', repeat('c', 64), 'login', 0, 5, now() + interval '5 minutes');

DO $$
BEGIN
  IF public.verify_phone_otp_attempt('00000000-0000-0000-0000-000000000002', repeat('c', 64)) <> 'verified' THEN
    RAISE EXCEPTION 'correct OTP should verify';
  END IF;
  IF public.verify_phone_otp_attempt('00000000-0000-0000-0000-000000000002', repeat('c', 64)) <> 'expired_or_consumed' THEN
    RAISE EXCEPTION 'verified OTP must not be reusable';
  END IF;
END;
$$;

-- No direct table or RPC access for client roles.
DO $$
BEGIN
  IF has_table_privilege('anon', 'public.phone_otp_challenges', 'SELECT') THEN
    RAISE EXCEPTION 'anon must not read OTP challenges';
  END IF;
  IF has_function_privilege('anon', 'public.verify_phone_otp_attempt(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute OTP verification';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.verify_phone_otp_attempt(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must execute OTP verification';
  END IF;
END;
$$;
