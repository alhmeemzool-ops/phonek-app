-- Run after 202612100002_scalability_foundation.sql and 202612100003_push_notification_outbox.sql in staging.
-- Read-only assertions: this file does not create, update, or delete application data.
do $$
declare
  v_security_definer boolean;
begin
  if to_regclass('public.listings_active_created_at_idx') is null then
    raise exception 'Missing index: listings_active_created_at_idx';
  end if;
  if to_regclass('public.listings_seller_created_at_idx') is null then
    raise exception 'Missing index: listings_seller_created_at_idx';
  end if;
  if to_regclass('public.chat_threads_buyer_created_at_idx') is null then
    raise exception 'Missing index: chat_threads_buyer_created_at_idx';
  end if;
  if to_regclass('public.chat_threads_seller_created_at_idx') is null then
    raise exception 'Missing index: chat_threads_seller_created_at_idx';
  end if;
  if to_regclass('public.chat_messages_thread_created_at_idx') is null then
    raise exception 'Missing index: chat_messages_thread_created_at_idx';
  end if;
  if to_regclass('public.listing_events_seller_created_at_idx') is null then
    raise exception 'Missing index: listing_events_seller_created_at_idx';
  end if;
  if to_regclass('public.push_tokens_user_enabled_idx') is null then
    raise exception 'Missing index: push_tokens_user_enabled_idx';
  end if;
  if to_regclass('private.api_rate_limits') is null then
    raise exception 'Missing private.api_rate_limits table';
  end if;
  if to_regclass('private.push_notification_outbox') is null then
    raise exception 'Missing private.push_notification_outbox table';
  end if;
  if to_regclass('private.provider_circuit_breakers') is null then
    raise exception 'Missing private.provider_circuit_breakers table';
  end if;
  if to_regclass('private.push_outbox_ready_idx') is null then
    raise exception 'Missing push_outbox_ready_idx';
  end if;
  if to_regclass('private.push_outbox_expired_lease_idx') is null then
    raise exception 'Missing push_outbox_expired_lease_idx';
  end if;
  if to_regclass('private.push_outbox_terminal_retention_idx') is null then
    raise exception 'Missing push_outbox_terminal_retention_idx';
  end if;
  if not exists (
    select 1 from pg_trigger
    where tgname = 'trg_enqueue_chat_push_notification'
      and tgrelid = 'public.chat_messages'::regclass
      and not tgisinternal
  ) then
    raise exception 'Missing chat push outbox trigger';
  end if;
  if has_function_privilege('authenticated', 'public.claim_push_notification_jobs(integer)', 'EXECUTE') then
    raise exception 'Authenticated role must not claim push jobs';
  end if;
  if not has_function_privilege('service_role', 'public.claim_push_notification_jobs(integer)', 'EXECUTE') then
    raise exception 'Service role must be able to claim push jobs';
  end if;
  if has_function_privilege('authenticated', 'public.purge_push_notification_jobs(integer)', 'EXECUTE') then
    raise exception 'Authenticated role must not purge push jobs';
  end if;
  if not has_function_privilege('service_role', 'public.purge_push_notification_jobs(integer)', 'EXECUTE') then
    raise exception 'Service role must be able to purge terminal push jobs';
  end if;
  if has_function_privilege('authenticated', 'public.try_acquire_provider_circuit(text)', 'EXECUTE') then
    raise exception 'Authenticated role must not acquire provider circuit';
  end if;
  if not has_function_privilege('service_role', 'public.try_acquire_provider_circuit(text)', 'EXECUTE') then
    raise exception 'Service role must be able to acquire provider circuit';
  end if;
  if has_function_privilege('authenticated', 'public.record_provider_circuit_result(text,boolean,text)', 'EXECUTE') then
    raise exception 'Authenticated role must not change provider circuit state';
  end if;
  if not has_function_privilege('service_role', 'public.record_provider_circuit_result(text,boolean,text)', 'EXECUTE') then
    raise exception 'Service role must be able to record provider circuit results';
  end if;

  if has_function_privilege('anon', 'public.consume_api_rate_limit(uuid,text,integer,integer)', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.consume_api_rate_limit(uuid,text,integer,integer)', 'EXECUTE') then
    raise exception 'Client roles must not execute the shared Edge Function rate limiter';
  end if;
  if not has_function_privilege('service_role', 'public.consume_api_rate_limit(uuid,text,integer,integer)', 'EXECUTE') then
    raise exception 'Service role must execute the shared Edge Function rate limiter';
  end if;

  if has_function_privilege('anon', 'public.get_seller_contact(uuid)', 'EXECUTE') then
    raise exception 'Anonymous role must not execute get_seller_contact';
  end if;
  if not has_function_privilege('authenticated', 'public.get_seller_contact(uuid)', 'EXECUTE') then
    raise exception 'Authenticated role must be able to execute get_seller_contact';
  end if;

  select p.prosecdef into v_security_definer
  from pg_proc p
  where p.oid = 'public.get_seller_contact(uuid)'::regprocedure;

  if v_security_definer is distinct from true then
    raise exception 'get_seller_contact must remain SECURITY DEFINER';
  end if;

  raise notice 'PhoneK scalability foundation smoke checks passed.';
end;
$$;
