-- Behavior tests for PhoneK scalability migrations.
-- Runs in a disposable PostgreSQL fixture database and rolls back all test data.
begin;

do $$
declare
  v_buyer uuid := '00000000-0000-4000-8000-000000000001';
  v_seller uuid := '00000000-0000-4000-8000-000000000002';
  v_thread uuid := '00000000-0000-4000-8000-000000000003';
  v_message_one uuid := '00000000-0000-4000-8000-000000000004';
  v_message_two uuid := '00000000-0000-4000-8000-000000000005';
  v_job record;
  v_contact jsonb;
  v_state text;
  v_count integer;
  v_rate_limited boolean := false;
  i integer;
begin
  insert into auth.users(id) values (v_buyer), (v_seller);
  insert into public.profiles(id, phone, whatsapp)
  values (v_seller, '0912345678', '249912345678');
  insert into public.chat_threads(id, buyer_id, seller_id)
  values (v_thread, v_buyer, v_seller);
  insert into public.push_tokens(user_id, token, enabled)
  values (v_buyer, 'test-device-token', true);

  -- One chat message must atomically enqueue one job for the recipient device.
  insert into public.chat_messages(id, thread_id, sender_id, text, type)
  values (v_message_one, v_thread, v_seller, 'hello', 'text');

  select count(*) into v_count
  from private.push_notification_outbox
  where message_id = v_message_one
    and recipient_id = v_buyer;
  if v_count <> 1 then
    raise exception 'Expected one outbox job for the recipient device; got %', v_count;
  end if;

  -- A worker claim moves the job to processing and returns it exactly once
  -- while the lease is active.
  select * into v_job
  from public.claim_push_notification_jobs(10);
  if v_job.id is null or v_job.message_id <> v_message_one then
    raise exception 'Worker did not claim the first queued message';
  end if;

  if not public.complete_push_notification_job(v_job.id) then
    raise exception 'Worker could not mark a claimed job as sent';
  end if;

  select count(*) into v_count
  from public.claim_push_notification_jobs(10);
  if v_count <> 0 then
    raise exception 'A sent job was claimed again';
  end if;

  -- Retryable failures return to pending; the fifth failed attempt is terminal.
  insert into public.chat_messages(id, thread_id, sender_id, text, type)
  values (v_message_two, v_thread, v_seller, 'retry me', 'text');

  select * into v_job
  from public.claim_push_notification_jobs(10);
  if v_job.id is null or v_job.message_id <> v_message_two then
    raise exception 'Worker did not claim the second queued message';
  end if;

  v_state := public.fail_push_notification_job(v_job.id, 'test_transient', true);
  if v_state <> 'pending' then
    raise exception 'Expected retryable job to return to pending; got %', v_state;
  end if;

  update private.push_notification_outbox
  set attempt_count = 4,
      available_at = clock_timestamp()
  where id = v_job.id;

  select * into v_job
  from public.claim_push_notification_jobs(10);
  if v_job.id is null or v_job.attempt_count <> 5 then
    raise exception 'Expected fifth attempt to be claimed';
  end if;

  v_state := public.fail_push_notification_job(v_job.id, 'test_exhausted', true);
  if v_state <> 'failed' then
    raise exception 'Expected fifth retryable failure to become terminal; got %', v_state;
  end if;

  -- Persistent FCM circuit opens after five provider failures, allows one
  -- half-open probe after cooldown, and closes again after a successful probe.
  if not public.try_acquire_provider_circuit('fcm') then
    raise exception 'New FCM circuit should start closed';
  end if;
  for i in 1..5 loop
    perform public.record_provider_circuit_result('fcm', false, 'test_provider_failure');
  end loop;

  if public.try_acquire_provider_circuit('fcm') then
    raise exception 'FCM circuit should open after five failures';
  end if;

  update private.provider_circuit_breakers
  set opened_until = clock_timestamp() - interval '1 second'
  where provider = 'fcm';

  if not public.try_acquire_provider_circuit('fcm') then
    raise exception 'FCM circuit should allow a half-open probe after cooldown';
  end if;

  perform public.record_provider_circuit_result('fcm', true, null);
  if not public.try_acquire_provider_circuit('fcm') then
    raise exception 'Successful half-open probe should close the FCM circuit';
  end if;

  -- Shared Edge Function rate limiter accepts exactly the configured
  -- number of requests and rejects the next request for the same actor/action.
  if not public.consume_api_rate_limit(v_buyer, 'push_dispatch_test', 60, 2) then
    raise exception 'First shared rate-limit request should be allowed';
  end if;
  if not public.consume_api_rate_limit(v_buyer, 'push_dispatch_test', 60, 2) then
    raise exception 'Second shared rate-limit request should be allowed';
  end if;
  if public.consume_api_rate_limit(v_buyer, 'push_dispatch_test', 60, 2) then
    raise exception 'Third shared rate-limit request should be rejected';
  end if;

  -- Seller-contact RPC returns the existing payload and enforces an atomic
  -- per-account 30-lookups/hour limit with the PostgREST PT429 SQLSTATE.
  perform set_config('request.jwt.claim.sub', v_buyer::text, true);
  v_contact := public.get_seller_contact(v_seller);
  if v_contact->>'phone' <> '0912345678'
     or v_contact->>'whatsapp' <> '249912345678' then
    raise exception 'Seller contact RPC changed its response shape or values';
  end if;

  for i in 2..30 loop
    perform public.get_seller_contact(v_seller);
  end loop;

  begin
    perform public.get_seller_contact(v_seller);
    raise exception 'Expected seller contact rate limit to reject request 31';
  exception
    when sqlstate 'PT429' then
      v_rate_limited := true;
  end;

  if not v_rate_limited then
    raise exception 'Seller contact rate limit did not raise PT429';
  end if;
end;
$$;

rollback;
