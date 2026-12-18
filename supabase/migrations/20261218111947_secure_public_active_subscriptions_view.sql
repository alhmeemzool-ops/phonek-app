-- Make the public active-subscription view obey the underlying table's RLS.
-- Anonymous users may see only the shop_id/status/ends_at columns for active,
-- non-expired subscriptions; all other subscription fields remain private.
ALTER VIEW public.public_active_subscriptions
  SET (security_invoker = true);

CREATE POLICY public_active_subscriptions_anon_read
  ON public.shop_subscriptions
  FOR SELECT
  TO anon
  USING (status = 'active' AND ends_at > now());

GRANT SELECT (shop_id, status, ends_at)
  ON public.shop_subscriptions
  TO anon;

GRANT SELECT
  ON public.public_active_subscriptions
  TO anon, authenticated;
