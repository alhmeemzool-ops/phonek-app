-- PhoneK: harden swap responses.
--
-- The previous implementation read the thread through the message and then
-- compared t.seller_id to auth.uid(). A missing thread made t.seller_id NULL,
-- so the comparison did not raise and the message could still be updated.
-- This version checks every precondition explicitly and fails closed.

create or replace function public.respond_to_swap(p_message_id uuid, p_accept boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  message_row public.chat_messages%rowtype;
  thread_row public.chat_threads%rowtype;
  next_payload jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into message_row
  from public.chat_messages
  where id = p_message_id;

  if not found then
    raise exception 'Message not found' using errcode = 'P0002';
  end if;

  if message_row.thread_id is null then
    raise exception 'Message is not attached to a thread' using errcode = '42501';
  end if;

  select * into thread_row
  from public.chat_threads
  where id = message_row.thread_id;

  if not found then
    raise exception 'Thread not found' using errcode = 'P0002';
  end if;

  if thread_row.seller_id is distinct from auth.uid() then
    raise exception 'Only the seller can answer a swap offer' using errcode = '42501';
  end if;

  if message_row.type is distinct from 'swap' then
    raise exception 'Message is not a swap offer' using errcode = '42501';
  end if;

  if coalesce(message_row.payload ->> 'status', 'pending') <> 'pending' then
    raise exception 'Swap offer was already answered' using errcode = '42501';
  end if;

  next_payload := coalesce(message_row.payload, '{}'::jsonb)
    || jsonb_build_object('status', case when p_accept then 'accepted' else 'rejected' end);

  update public.chat_messages
  set payload = next_payload
  where id = message_row.id;
end;
$$;

revoke all on function public.respond_to_swap(uuid, boolean) from public, anon;
grant execute on function public.respond_to_swap(uuid, boolean) to authenticated;

comment on function public.respond_to_swap(uuid, boolean) is
  'Seller-only swap response with explicit thread, type and state checks.';
