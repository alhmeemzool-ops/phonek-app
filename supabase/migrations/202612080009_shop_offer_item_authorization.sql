-- PhoneK round 2: a shop offer may only reference listings owned by that shop.
--
-- The original shop_offer_items_owner_write policy was FOR ALL, so it OR'ed
-- with the validated insert policy and allowed attaching another seller's
-- listing. Replace it with per-command policies that validate the listing.

alter table public.shop_offer_items enable row level security;
grant select, insert, update, delete on public.shop_offer_items to authenticated;

drop policy if exists shop_offer_items_owner_write on public.shop_offer_items;
drop policy if exists shop_offer_items_owner_insert on public.shop_offer_items;
drop policy if exists shop_offer_items_owner_update on public.shop_offer_items;
drop policy if exists shop_offer_items_owner_delete on public.shop_offer_items;
drop policy if exists shop_offer_items_owner_validated_write on public.shop_offer_items;

create policy shop_offer_items_owner_insert
on public.shop_offer_items for insert to authenticated
with check (
  exists (
    select 1
    from public.shop_offers o
    join public.listings l on l.id = listing_id
    where o.id = offer_id
      and o.shop_id = auth.uid()
      and l.seller_id = auth.uid()
      and l.status = 'active'
      and coalesce(l.price_on_call, false) = false
  )
);

create policy shop_offer_items_owner_update
on public.shop_offer_items for update to authenticated
using (
  exists (
    select 1 from public.shop_offers o
    where o.id = offer_id and o.shop_id = auth.uid()
  )
)
with check (
  exists (
    select 1
    from public.shop_offers o
    join public.listings l on l.id = listing_id
    where o.id = offer_id
      and o.shop_id = auth.uid()
      and l.seller_id = auth.uid()
      and l.status = 'active'
      and coalesce(l.price_on_call, false) = false
  )
);

create policy shop_offer_items_owner_delete
on public.shop_offer_items for delete to authenticated
using (
  exists (
    select 1 from public.shop_offers o
    where o.id = offer_id and o.shop_id = auth.uid()
  )
);

notify pgrst, 'reload schema';
