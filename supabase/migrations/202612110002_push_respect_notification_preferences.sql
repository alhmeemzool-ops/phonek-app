-- Keep the durable push queue aligned with each recipient's notification settings.
-- Chat-message jobs are not enqueued when the recipient disabled message notifications.
create or replace function private.enqueue_chat_push_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient_id uuid;
begin
  select case
    when t.buyer_id = new.sender_id then t.seller_id
    when t.seller_id = new.sender_id then t.buyer_id
    else null
  end
  into v_recipient_id
  from public.chat_threads t
  where t.id = new.thread_id;

  if v_recipient_id is null then
    return new;
  end if;

  insert into private.push_notification_outbox (
    message_id, thread_id, sender_id, recipient_id, push_token_id
  )
  select
    new.id, new.thread_id, new.sender_id, v_recipient_id, pt.id
  from public.push_tokens pt
  where pt.user_id = v_recipient_id
    and pt.enabled = true
    and coalesce((
      select np.messages
      from public.notification_preferences np
      where np.user_id = v_recipient_id
    ), true) = true
  on conflict (message_id, push_token_id) do nothing;

  return new;
end;
$$;
