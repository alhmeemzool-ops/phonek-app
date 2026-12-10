-- Run after 202612100002_scalability_foundation.sql in staging.
-- Read-only assertions: this file does not create, update, or delete application data.
do $$
declare
  v_function record;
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

  if has_function_privilege('anon', 'public.get_seller_contact(uuid)', 'EXECUTE') then
    raise exception 'Anonymous role must not execute get_seller_contact';
  end if;
  if not has_function_privilege('authenticated', 'public.get_seller_contact(uuid)', 'EXECUTE') then
    raise exception 'Authenticated role must be able to execute get_seller_contact';
  end if;

  select p.prosecdef into v_function
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'get_seller_contact'
    and pg_get_function_identity_arguments(p.oid) = 'seller_id uuid';

  if v_function is null or not v_function.prosecdef then
    raise exception 'get_seller_contact must remain SECURITY DEFINER';
  end if;

  raise notice 'PhoneK scalability foundation smoke checks passed.';
end;
$$;
