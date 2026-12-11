-- PhoneK round 2: chat thread and message integrity.
--
-- The base chat tables are created outside this repository, so these triggers
-- enforce the invariants that RLS alone cannot express: a participant cannot
-- forge a sender, attach a thread to another seller's listing, rewrite a sent
-- message, or change a swap decision without being the seller.

create or replace function public.protect_chat_thread()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  listing_seller uuid;
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    if new.buyer_id is null or new.seller_id is null or new.buyer_id = new.seller_id then
      raise exception 'Invalid chat participants' using errcode = '42501';
    end if;
    if uid <> new.buyer_id and uid <> new.seller_id then
      raise exception 'Not a chat participant' using errcode = '42501';
    end if;
    if new.listing_id is not null then
      select l.seller_id into listing_seller
      from public.listings l
      where l.id = new.listing_id;
      if listing_seller is null or listing_seller <> new.seller_id then
        raise exception 'Chat seller does not own the listing' using errcode = '42501';
      end if;
    end if;
    return new;
  end if;

  if new.buyer_id is distinct from old.buyer_id
     or new.seller_id is distinct from old.seller_id
     or new.listing_id is distinct from old.listing_id then
    raise exception 'Cannot change chat thread ownership' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_chat_thread() from public, anon, authenticated;
grant execute on function public.protect_chat_thread() to postgres, service_role;

create or replace function public.protect_chat_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  thread_buyer uuid;
  thread_seller uuid;
  thread_listing uuid;
  listing_seller uuid;
  listing_accepts_swap boolean;
  listing_price_on_call boolean;
  voice_path text;
  voice_duration integer;
  lat double precision;
  lon double precision;
begin
  if public.is_admin()
     or auth.role() = 'service_role'
     or (uid is null and auth.role() is null) then
    return new;
  end if;
  if uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if tg_op = 'DELETE' then
    raise exception 'Messages cannot be deleted' using errcode = '42501';
  end if;

  if tg_op = 'UPDATE' then
    if new.sender_id is distinct from old.sender_id
       or new.thread_id is distinct from old.thread_id
       or new.type is distinct from old.type
       or new.text is distinct from old.text
       or new.offer_amount is distinct from old.offer_amount
       or new.created_at is distinct from old.created_at then
      raise exception 'Sent messages are immutable' using errcode = '42501';
    end if;

    if new.status is distinct from old.status then
      if uid = old.sender_id then
        raise exception 'Senders cannot change receipt status' using errcode = '42501';
      end if;
      if not (
        (old.status = 'sent' and new.status in ('delivered', 'read'))
        or (old.status = 'delivered' and new.status = 'read')
      ) then
        raise exception 'Invalid receipt transition' using errcode = '42501';
      end if;
      select t.buyer_id, t.seller_id into thread_buyer, thread_seller
      from public.chat_threads t where t.id = old.thread_id;
      if uid <> thread_buyer and uid <> thread_seller then
        raise exception 'Not a chat participant' using errcode = '42501';
      end if;
    end if;

    if new.payload is distinct from old.payload then
      if old.type::text <> 'swap' then
        raise exception 'Message payload is immutable' using errcode = '42501';
      end if;
      select t.seller_id into thread_seller
      from public.chat_threads t where t.id = old.thread_id;
      if uid <> thread_seller then
        raise exception 'Only the seller can answer a swap' using errcode = '42501';
      end if;
      if (old.payload - 'status') is distinct from (new.payload - 'status') then
        raise exception 'Swap payload is immutable except for status' using errcode = '42501';
      end if;
      if coalesce(old.payload ->> 'status', 'pending') <> 'pending'
         or coalesce(new.payload ->> 'status', '') not in ('accepted', 'rejected') then
        raise exception 'Invalid swap transition' using errcode = '42501';
      end if;
    end if;
    return new;
  end if;

  -- INSERT
  if new.sender_id is distinct from uid then
    raise exception 'Message sender must be the caller' using errcode = '42501';
  end if;

  select t.buyer_id, t.seller_id, t.listing_id
    into thread_buyer, thread_seller, thread_listing
  from public.chat_threads t
  where t.id = new.thread_id;

  if thread_buyer is null or thread_seller is null then
    raise exception 'Chat thread not found' using errcode = '42501';
  end if;
  if uid <> thread_buyer and uid <> thread_seller then
    raise exception 'Not a chat participant' using errcode = '42501';
  end if;

  if new.type::text not in ('text', 'image', 'location', 'priceOffer', 'offer', 'swap', 'voice') then
    raise exception 'Unsupported message type' using errcode = '42501';
  end if;

  if new.status is null then
    new.status := 'sent';
  end if;

  if new.type::text = 'offer' then
    if coalesce(new.offer_amount, 0) <= 0 then
      raise exception 'Offer amount must be positive' using errcode = '42501';
    end if;
    if thread_listing is not null then
      select l.price_on_call into listing_price_on_call
      from public.listings l where l.id = thread_listing;
      if coalesce(listing_price_on_call, false) then
        raise exception 'Offers are disabled for this listing' using errcode = '42501';
      end if;
    end if;
  end if;

  if new.type::text = 'swap' then
    if thread_listing is null then
      raise exception 'Swap requires a listing' using errcode = '42501';
    end if;
    select l.seller_id, l.accepts_swap into listing_seller, listing_accepts_swap
    from public.listings l where l.id = thread_listing;
    if listing_seller is null or listing_seller <> thread_seller then
      raise exception 'Listing does not belong to the chat seller' using errcode = '42501';
    end if;
    if not coalesce(listing_accepts_swap, false) then
      raise exception 'Listing does not accept swaps' using errcode = '42501';
    end if;
    if uid <> thread_buyer then
      raise exception 'Only the buyer can offer a swap' using errcode = '42501';
    end if;
    if new.payload is null or coalesce(new.payload ->> 'status', 'pending') <> 'pending' then
      raise exception 'Invalid swap payload' using errcode = '42501';
    end if;
  end if;

  if new.type::text = 'voice' then
    if new.payload is null then
      raise exception 'Voice payload required' using errcode = '42501';
    end if;
    voice_path := new.payload ->> 'path';
    if voice_path is null or voice_path not like new.thread_id::text || '/%' then
      raise exception 'Voice path must belong to the thread' using errcode = '42501';
    end if;
    voice_duration := (new.payload ->> 'duration_seconds')::integer;
    if voice_duration is null or voice_duration < 1 or voice_duration > 600 then
      raise exception 'Invalid voice duration' using errcode = '42501';
    end if;
  end if;

  if new.type::text = 'location' then
    if new.payload is null then
      raise exception 'Location payload required' using errcode = '42501';
    end if;
    lat := (new.payload ->> 'latitude')::double precision;
    lon := (new.payload ->> 'longitude')::double precision;
    if lat is null or lon is null or lat < -90 or lat > 90 or lon < -180 or lon > 180 then
      raise exception 'Invalid location' using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_chat_message() from public, anon, authenticated;
grant execute on function public.protect_chat_message() to postgres, service_role;

drop trigger if exists protect_chat_thread on public.chat_threads;
create trigger protect_chat_thread
before insert or update on public.chat_threads
for each row execute function public.protect_chat_thread();

drop trigger if exists protect_chat_message on public.chat_messages;
create trigger protect_chat_message
before insert or update or delete on public.chat_messages
for each row execute function public.protect_chat_message();

notify pgrst, 'reload schema';
