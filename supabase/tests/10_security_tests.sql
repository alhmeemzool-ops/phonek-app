-- PhoneK SQL security tests.
-- Run after 00_stub.sql and the 20261208* migrations.
-- Every block rolls back, so the database is left unchanged.

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- Fixtures (inserted as postgres, so RLS and triggers are bypassed).
-- ---------------------------------------------------------------------------
insert into public.profiles (id, name, phone, whatsapp, is_shop, is_admin) values
  ('11111111-1111-1111-1111-111111111111', 'Seller', '+249900000010', '+249900000010', true, false),
  ('22222222-2222-2222-2222-222222222222', 'Admin',  '+249900000011', '+249900000011', false, true),
  ('33333333-3333-3333-3333-333333333333', 'Buyer',  '+249900000012', '+249900000012', false, false);

insert into public.listings (id, seller_id, title, status, rejection_reason) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Active', 'active', null),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '11111111-1111-1111-1111-111111111111', 'Seller frozen', 'frozen', null),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc', '11111111-1111-1111-1111-111111111111', 'Rejected', 'rejected', 'policy'),
  ('dddddddd-dddd-dddd-dddd-dddddddddddd', '11111111-1111-1111-1111-111111111111', 'Pending', 'pending_review', null),
  ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', '11111111-1111-1111-1111-111111111111', 'Sold', 'sold', null);

insert into public.chat_threads (id, buyer_id, seller_id) values
  ('ffffffff-ffff-ffff-ffff-ffffffffffff',
   '33333333-3333-3333-3333-333333333333',
   '11111111-1111-1111-1111-111111111111');

insert into public.chat_messages (id, thread_id, sender_id, type, payload) values
  ('99999999-9999-9999-9999-999999999999',
   'ffffffff-ffff-ffff-ffff-ffffffffffff',
   '33333333-3333-3333-3333-333333333333',
   'swap', '{"status":"pending"}'),
  ('88888888-8888-8888-8888-888888888888',
   null,
   '33333333-3333-3333-3333-333333333333',
   'swap', '{"status":"pending"}'),
  ('77777777-7777-7777-7777-777777777777',
   '00000000-0000-0000-0000-0000000000ff',
   '33333333-3333-3333-3333-333333333333',
   'swap', '{"status":"pending"}');

-- ---------------------------------------------------------------------------
-- P-01 / P-03: profile privilege guard
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select public.expect_sqlstate(
  $sql$update public.profiles set is_admin = true
        where id = '11111111-1111-1111-1111-111111111111'$sql$,
  '42501',
  'shop owner must not self-grant admin');

select public.expect_sqlstate(
  $sql$update public.profiles set is_shop = false
        where id = '11111111-1111-1111-1111-111111111111'$sql$,
  '42501',
  'shop owner must not change is_shop');

select public.expect_sqlstate(
  $sql$update public.profiles set shop_verification_status = 'approved'
        where id = '11111111-1111-1111-1111-111111111111'$sql$,
  '42501',
  'shop owner must not self-approve verification');

update public.profiles
set name = 'Seller updated'
where id = '11111111-1111-1111-1111-111111111111';

select public.assert_true(
  (select name = 'Seller updated' from public.profiles
   where id = '11111111-1111-1111-1111-111111111111'),
  'shop owner must still edit presentation fields');
rollback;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

update public.profiles
set is_admin = true
where id = '11111111-1111-1111-1111-111111111111';

select public.assert_true(
  (select is_admin from public.profiles
   where id = '11111111-1111-1111-1111-111111111111'),
  'admin must be able to grant the admin flag');
rollback;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

update public.profiles
set name = 'Hijacked'
where id = '11111111-1111-1111-1111-111111111111';

reset role;
select public.assert_true(
  (select name <> 'Hijacked' from public.profiles
   where id = '11111111-1111-1111-1111-111111111111'),
  'RLS must block cross-user profile updates');
rollback;

-- ---------------------------------------------------------------------------
-- P-02 / P-24: listing status transitions
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

update public.listings set status = 'frozen'
where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select public.assert_true(
  (select status = 'frozen' from public.listings
   where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'seller may freeze an active listing');

-- Restore the first listing and re-freeze the second so later content-edit
-- tests run against the intended statuses.
update public.listings set status = 'active'
where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

update public.listings set status = 'active'
where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
select public.assert_true(
  (select status = 'active' from public.listings
   where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  'seller may unfreeze a seller-frozen listing');

update public.listings set status = 'frozen'
where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

select public.expect_sqlstate(
  $sql$update public.listings set status = 'active'
        where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'$sql$,
  '42501',
  'seller must not approve an admin-rejected listing');

update public.listings set status = 'pending_review'
where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc';
select public.assert_true(
  (select status = 'pending_review' and rejection_reason is null
   from public.listings
   where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'),
  'seller may request re-review and the rejection reason is cleared');

select public.expect_sqlstate(
  $sql$update public.listings set status = 'active'
        where id = 'dddddddd-dddd-dddd-dddd-dddddddddddd'$sql$,
  '42501',
  'seller must not approve a pending listing');

select public.expect_sqlstate(
  $sql$update public.listings set status = 'active'
        where id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee'$sql$,
  '42501',
  'seller must not reactivate a sold listing');

update public.listings set title = 'Edited title'
where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select public.assert_true(
  (select status = 'pending_review' from public.listings
   where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'editing an active listing sends it back to review');

select public.expect_sqlstate(
  $sql$update public.listings set title = 'Nope'
        where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'$sql$,
  '42501',
  'seller must not edit a frozen listing');

select public.expect_sqlstate(
  $sql$update public.listings set is_featured = true
        where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$sql$,
  '42501',
  'seller must not feature a listing');

select public.expect_sqlstate(
  $sql$update public.listings set reviewed_by = '11111111-1111-1111-1111-111111111111'
        where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$sql$,
  '42501',
  'seller must not write moderation fields');

select public.expect_sqlstate(
  $sql$update public.listings set seller_id = '33333333-3333-3333-3333-333333333333'
        where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$sql$,
  '42501',
  'seller must not transfer a listing');

select public.expect_sqlstate(
  $sql$insert into public.listings (id, seller_id, title, status)
        values ('12121212-1212-1212-1212-121212121212',
                '11111111-1111-1111-1111-111111111111', 'Bypass', 'active')$sql$,
  '42501',
  'seller must not insert an already active listing');

select public.expect_sqlstate(
  $sql$insert into public.listings (id, seller_id, title, status, is_featured)
        values ('13131313-1313-1313-1313-131313131313',
                '11111111-1111-1111-1111-111111111111', 'Featured', 'pending_review', true)$sql$,
  '42501',
  'seller must not self-feature a new listing');

insert into public.listings (id, seller_id, title, status)
values ('14141414-1414-1414-1414-141414141414',
        '11111111-1111-1111-1111-111111111111', 'Valid', 'pending_review');
select public.assert_true(
  (select count(*) = 1 from public.listings
   where id = '14141414-1414-1414-1414-141414141414'),
  'seller may submit a pending listing');
rollback;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

update public.listings set status = 'active'
where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc';
select public.assert_true(
  (select status = 'active' from public.listings
   where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'),
  'admin may approve a rejected listing');
rollback;

-- ---------------------------------------------------------------------------
-- P-07: seller contact extraction limit
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

do $$
declare
  i integer;
begin
  for i in 1..20 loop
    perform public.get_seller_contact(
      ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid
    );
  end loop;
end;
$$;

select public.expect_sqlstate(
  $sql$select public.get_seller_contact('00000000-0000-0000-0000-000000000021'::uuid)$sql$,
  '42901',
  '21st distinct seller reveal must be rate limited');

select public.get_seller_contact('00000000-0000-0000-0000-000000000001'::uuid);

reset role;
select public.assert_true(
  (select count(*) = 20 from public.seller_contact_events),
  'only distinct reveals are recorded');
rollback;

begin;
set local role anon;
select public.expect_sqlstate(
  $sql$select public.get_seller_contact('00000000-0000-0000-0000-000000000001'::uuid)$sql$,
  '42501',
  'anonymous callers must not read seller contacts');
rollback;

-- ---------------------------------------------------------------------------
-- P-16: swap response authorization
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select public.expect_sqlstate(
  $sql$select public.respond_to_swap('99999999-9999-9999-9999-999999999999'::uuid, true)$sql$,
  '42501',
  'buyer must not answer the seller swap offer');
rollback;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select public.respond_to_swap('99999999-9999-9999-9999-999999999999'::uuid, true);
select public.assert_true(
  (select payload ->> 'status' = 'accepted' from public.chat_messages
   where id = '99999999-9999-9999-9999-999999999999'),
  'seller may answer the swap offer');

select public.expect_sqlstate(
  $sql$select public.respond_to_swap('88888888-8888-8888-8888-888888888888'::uuid, true)$sql$,
  '42501',
  'message without a thread must be rejected');

select public.expect_sqlstate(
  $sql$select public.respond_to_swap('77777777-7777-7777-7777-777777777777'::uuid, true)$sql$,
  'P0002',
  'message with a missing thread must be rejected');
rollback;

-- ---------------------------------------------------------------------------
-- P-09: chat-voice storage path guard
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

insert into storage.objects (bucket_id, name)
values ('chat-voice', 'ffffffff-ffff-ffff-ffff-ffffffffffff/voice.m4a');
select public.assert_true(
  (select count(*) = 1 from storage.objects where bucket_id = 'chat-voice'),
  'thread participant may upload a voice note');

select public.expect_sqlstate(
  $sql$insert into storage.objects (bucket_id, name)
        values ('chat-voice', 'not-a-uuid/voice.m4a')$sql$,
  '42501',
  'malformed chat-voice folder must be denied, not raise a cast error');

select public.expect_sqlstate(
  $sql$insert into storage.objects (bucket_id, name)
        values ('chat-voice', '00000000-0000-0000-0000-0000000000ff/voice.m4a')$sql$,
  '42501',
  'non-participant must not upload to another thread');

reset role;
insert into storage.objects (bucket_id, name)
values ('chat-voice', '00000000-0000-0000-0000-0000000000ff/other.m4a');
set local role authenticated;
select public.assert_true(
  (select count(*) = 1 from storage.objects where bucket_id = 'chat-voice'),
  'participant must not read another thread voice note');
rollback;

-- ---------------------------------------------------------------------------
-- P-06: atomic OTP verification
-- ---------------------------------------------------------------------------
begin;
set local role service_role;

insert into public.phone_otp_challenges (phone_e164, code_hash, max_attempts, expires_at)
values ('+249900000001', 'right', 3, now() + interval '5 minutes');

select public.assert_true(
  (public.verify_otp_challenge('+249900000001', 'wrong') ->> 'status') = 'mismatch',
  'first wrong OTP is a mismatch');
select public.assert_true(
  (public.verify_otp_challenge('+249900000001', 'wrong') ->> 'status') = 'mismatch',
  'second wrong OTP is a mismatch');
select public.assert_true(
  (public.verify_otp_challenge('+249900000001', 'wrong') ->> 'status') = 'mismatch',
  'third wrong OTP is a mismatch');
select public.assert_true(
  (public.verify_otp_challenge('+249900000001', 'wrong') ->> 'status') = 'too_many_attempts',
  'attempts are capped');
select public.assert_true(
  (public.verify_otp_challenge('+249900000001', 'right') ->> 'status') = 'too_many_attempts',
  'correct code cannot bypass the attempt cap');

insert into public.phone_otp_challenges (phone_e164, code_hash, max_attempts, expires_at)
values ('+249900000002', 'right', 5, now() + interval '5 minutes');
select public.assert_true(
  (public.verify_otp_challenge('+249900000002', 'right') ->> 'status') = 'ok',
  'correct OTP is accepted');
select public.assert_true(
  (public.verify_otp_challenge('+249900000002', 'right') ->> 'status') = 'not_found',
  'consumed OTP cannot be reused');

insert into public.phone_otp_challenges (phone_e164, code_hash, max_attempts, expires_at)
values ('+249900000003', 'legacy-hash', 5, now() + interval '5 minutes');
select public.assert_true(
  (public.verify_otp_challenge('+249900000003', 'new-hash', 'legacy-hash') ->> 'status') = 'ok',
  'legacy hashes still verify during the transition');
rollback;

-- ---------------------------------------------------------------------------
-- P-03: admin identity derives from the profile flag or app_metadata only
-- ---------------------------------------------------------------------------
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claims', '{"email":"alhmeemzool@gmail.com"}', true);
select public.assert_true(
  public.is_admin() = false,
  'a hardcoded email claim must not grant admin');

select set_config('request.jwt.claims', '{"app_metadata":{"role":"admin"}}', true);
select public.assert_true(
  public.is_admin() = true,
  'app_metadata role admin must grant admin');
rollback;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select public.assert_true(
  public.is_admin() = true,
  'profiles.is_admin must grant admin');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: shop subscriptions cannot self-activate
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.shop_subscriptions
  (id, shop_id, status, starts_at, ends_at, reviewed_by, payment_proof_path)
values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   '11111111-1111-1111-1111-111111111111', 'active',
   now(), now() + interval '1 year',
   '22222222-2222-2222-2222-222222222222',
   '11111111-1111-1111-1111-111111111111/proof.jpg');
select public.assert_true(
  (select status = 'pending' and starts_at is null and ends_at is null and reviewed_by is null
   from public.shop_subscriptions where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'shop must not self-activate a subscription');
select public.expect_sqlstate(
  $sql$insert into public.shop_subscriptions
        (shop_id, status, payment_proof_path)
        values ('11111111-1111-1111-1111-111111111111', 'pending', 'other/proof.jpg')$sql$,
  '42501',
  'subscription proof must stay inside the caller folder');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_subscriptions
  (id, shop_id, status, starts_at, ends_at, reviewed_by)
values
  ('a1000000-0000-0000-0000-000000000002',
   '11111111-1111-1111-1111-111111111111', 'active',
   now(), now() + interval '1 year',
   '22222222-2222-2222-2222-222222222222');
select public.assert_true(
  (select status = 'active' from public.shop_subscriptions
   where id = 'a1000000-0000-0000-0000-000000000002'),
  'admin must be able to activate a subscription');
rollback;

begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.shop_subscriptions (id, shop_id, status)
values ('a1000000-0000-0000-0000-000000000003',
        '11111111-1111-1111-1111-111111111111', 'pending');
select public.expect_sqlstate(
  $sql$update public.shop_subscriptions set status = 'active'
        where id = 'a1000000-0000-0000-0000-000000000003'$sql$,
  '42501',
  'shop must not update its own subscription status');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: accessories cannot bypass review
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.accessories (id, seller_id, title, category, price, city, status)
values ('a2000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'Case', 'جرابات', 100, 'Khartoum', 'active');
select public.assert_true(
  (select status = 'pending_review' from public.accessories
   where id = 'a2000000-0000-0000-0000-000000000001'),
  'seller must not self-approve an accessory');
select public.expect_sqlstate(
  $sql$update public.accessories set status = 'active'
        where id = 'a2000000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'seller must not approve an accessory after insert');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.accessories (id, seller_id, title, category, price, city, status)
values ('a2000000-0000-0000-0000-000000000002',
        '11111111-1111-1111-1111-111111111111', 'Case', 'جرابات', 100, 'Khartoum', 'pending_review');
update public.accessories set status = 'active'
where id = 'a2000000-0000-0000-0000-000000000002';
select public.assert_true(
  (select status = 'active' from public.accessories
   where id = 'a2000000-0000-0000-0000-000000000002'),
  'admin must be able to approve an accessory');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: reports cannot be forged and admin notes stay admin-only
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
insert into public.reports
  (id, reporter_id, listing_id, reason, status, admin_note, reviewed_by, reviewed_at)
values
  ('a3000000-0000-0000-0000-000000000001',
   '33333333-3333-3333-3333-333333333333',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'scam', 'resolved',
   'forged note', '22222222-2222-2222-2222-222222222222', now());
select public.assert_true(
  (select status = 'open' and admin_note is null and reviewed_by is null and reviewed_at is null
   from public.reports where id = 'a3000000-0000-0000-0000-000000000001'),
  'report moderation fields must be server-controlled');
rollback;

begin;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
insert into public.reports (id, reporter_id, listing_id, reason)
values ('a3000000-0000-0000-0000-000000000002',
        '33333333-3333-3333-3333-333333333333',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'scam');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select public.assert_true(
  (select count(*) = 0 from public.reports where id = 'a3000000-0000-0000-0000-000000000002'),
  'reporter must not read internal report rows or admin notes');
rollback;

begin;
insert into public.reports (id, reporter_id, listing_id, reason)
values ('a3000000-0000-0000-0000-000000000003',
        '33333333-3333-3333-3333-333333333333',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'scam');
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select public.assert_true(
  (select count(*) = 1 from public.reports where id = 'a3000000-0000-0000-0000-000000000003'),
  'admin must still read reports');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: shop applications cannot self-approve
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.shop_applications
  (id, user_id, shop_name, phone, city, latitude, longitude, address,
   verification_status, kyc_result, reviewed_by, reviewed_at, rejection_reason)
values
  ('a4000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'Shop', '+249900000010',
   'Khartoum', 15.5, 32.5, 'Street', 'approved', 'approved',
   '22222222-2222-2222-2222-222222222222', now(), 'forged');
select public.assert_true(
  (select verification_status = 'pending' and kyc_result = 'pending'
      and reviewed_by is null and reviewed_at is null and rejection_reason is null
   from public.shop_applications where id = 'a4000000-0000-0000-0000-000000000001'),
  'shop application verification fields must be server-controlled');
select public.expect_sqlstate(
  $sql$update public.shop_applications set verification_status = 'approved'
        where id = 'a4000000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'applicant must not approve its own shop application');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_applications
  (id, user_id, shop_name, phone, city, latitude, longitude)
values ('a4000000-0000-0000-0000-000000000002',
        '11111111-1111-1111-1111-111111111111', 'Shop', '+249900000010',
        'Khartoum', 15.5, 32.5);
update public.shop_applications set verification_status = 'approved'
where id = 'a4000000-0000-0000-0000-000000000002';
select public.assert_true(
  (select verification_status = 'approved' from public.shop_applications
   where id = 'a4000000-0000-0000-0000-000000000002'),
  'admin must be able to approve a shop application');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: live shop_verification_requests cannot be forged
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.shop_verification_requests
  (id, user_id, shop_name, phone, city, status, reviewed_by, reviewed_at, rejection_reason)
values
  ('a5000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'Shop', '+249900000010',
   'Khartoum', 'pending',
   '22222222-2222-2222-2222-222222222222', now(), 'forged');
select public.assert_true(
  (select reviewed_by is null and reviewed_at is null and rejection_reason is null
   from public.shop_verification_requests
   where id = 'a5000000-0000-0000-0000-000000000001'),
  'shop verification request moderation fields must be cleared on insert');
select public.expect_sqlstate(
  $sql$update public.shop_verification_requests
        set user_id = '33333333-3333-3333-3333-333333333333'
        where id = 'a5000000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'shop verification request owner must not be changed');
select public.expect_sqlstate(
  $sql$update public.shop_verification_requests set status = 'approved'
        where id = 'a5000000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'applicant must not approve a shop verification request');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_verification_requests
  (id, user_id, shop_name, phone, city)
values ('a5000000-0000-0000-0000-000000000002',
        '11111111-1111-1111-1111-111111111111', 'Shop', '+249900000010', 'Khartoum');
update public.shop_verification_requests set status = 'approved'
where id = 'a5000000-0000-0000-0000-000000000002';
select public.assert_true(
  (select status = 'approved' from public.shop_verification_requests
   where id = 'a5000000-0000-0000-0000-000000000002'),
  'admin must be able to approve a shop verification request');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: shop offer items may only reference the shop owner's listings
-- ---------------------------------------------------------------------------
begin;
insert into public.shop_offers (id, shop_id, title, discount_percent, starts_at, ends_at)
values ('a6000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'Offer', 10,
        now() - interval '1 hour', now() + interval '1 day');
insert into public.listings (id, seller_id, title, status)
values ('f1111111-1111-1111-1111-111111111111',
        '44444444-4444-4444-4444-444444444444', 'Other seller', 'active');
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

insert into public.shop_offer_items (offer_id, listing_id)
values ('a6000000-0000-0000-0000-000000000001',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select public.assert_true(
  (select count(*) = 1 from public.shop_offer_items
   where offer_id = 'a6000000-0000-0000-0000-000000000001'),
  'shop owner must be able to attach its own listing');

select public.expect_sqlstate(
  $sql$insert into public.shop_offer_items (offer_id, listing_id)
        values ('a6000000-0000-0000-0000-000000000001',
                'f1111111-1111-1111-1111-111111111111')$sql$,
  '42501',
  'shop owner must not attach another seller listing');

select public.expect_sqlstate(
  $sql$update public.shop_offer_items
        set listing_id = 'f1111111-1111-1111-1111-111111111111'
        where offer_id = 'a6000000-0000-0000-0000-000000000001'
          and listing_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$sql$,
  '42501',
  'shop owner must not replace its listing with another seller listing');

delete from public.shop_offer_items
where offer_id = 'a6000000-0000-0000-0000-000000000001'
  and listing_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select public.assert_true(
  (select count(*) = 0 from public.shop_offer_items
   where offer_id = 'a6000000-0000-0000-0000-000000000001'),
  'shop owner must be able to remove its own offer item');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: one FCM token belongs to one account
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select public.claim_push_token('test-token-1234567890', 'android');
select public.assert_true(
  (select count(*) = 1 and bool_and(user_id = '11111111-1111-1111-1111-111111111111')
      and bool_and(enabled)
   from public.push_tokens where token = 'test-token-1234567890'),
  'first account must own the token');

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select public.claim_push_token('test-token-1234567890', 'android');
select public.assert_true(
  (select count(*) = 1 and bool_and(user_id = '33333333-3333-3333-3333-333333333333')
   from public.push_tokens where token = 'test-token-1234567890'),
  'claiming a token must transfer it from the previous account');

select public.release_push_token('test-token-1234567890');
select public.assert_true(
  (select not enabled from public.push_tokens where token = 'test-token-1234567890'),
  'release must disable the token for the current account');
rollback;

begin;
select set_config('request.jwt.claim.sub', '', true);
select public.expect_sqlstate(
  $sql$select public.claim_push_token('test-token-1234567890', 'android')$sql$,
  '42501',
  'anonymous callers must not claim push tokens');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: chat participants, sender identity and swap decisions
-- ---------------------------------------------------------------------------
begin;
update public.listings set accepts_swap = true
where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
insert into public.chat_threads (id, listing_id, buyer_id, seller_id)
values ('a7000000-0000-0000-0000-000000000001',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        '33333333-3333-3333-3333-333333333333',
        '11111111-1111-1111-1111-111111111111');

insert into public.chat_messages (id, thread_id, sender_id, text, type, status)
values ('a7100000-0000-0000-0000-000000000001',
        'a7000000-0000-0000-0000-000000000001',
        '33333333-3333-3333-3333-333333333333', 'hello', 'text', 'sent');
select public.assert_true(
  (select sender_id = '33333333-3333-3333-3333-333333333333'
   from public.chat_messages where id = 'a7100000-0000-0000-0000-000000000001'),
  'buyer must send a message in its thread');

select public.expect_sqlstate(
  $sql$insert into public.chat_messages (thread_id, sender_id, text, type, status)
        values ('a7000000-0000-0000-0000-000000000001',
                '11111111-1111-1111-1111-111111111111', 'forged', 'text', 'sent')$sql$,
  '42501',
  'caller must not forge another sender');

insert into public.chat_messages (id, thread_id, sender_id, type, payload, status)
values ('a7100000-0000-0000-0000-000000000002',
        'a7000000-0000-0000-0000-000000000001',
        '33333333-3333-3333-3333-333333333333', 'swap',
        '{"status":"pending","model":"iPhone"}', 'sent');
select public.assert_true(
  (select payload ->> 'status' = 'pending' from public.chat_messages
   where id = 'a7100000-0000-0000-0000-000000000002'),
  'buyer must be able to send a swap when the listing accepts swaps');

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
update public.chat_messages
set payload = jsonb_set(payload, '{status}', '"accepted"')
where id = 'a7100000-0000-0000-0000-000000000002';
select public.assert_true(
  (select payload ->> 'status' = 'accepted' from public.chat_messages
   where id = 'a7100000-0000-0000-0000-000000000002'),
  'seller must be able to answer a swap');

-- The RPC's decline value must match the integrity trigger's accepted values.
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
insert into public.chat_messages (id, thread_id, sender_id, type, payload, status)
values ('a7100000-0000-0000-0000-000000000004',
        'a7000000-0000-0000-0000-000000000001',
        '33333333-3333-3333-3333-333333333333', 'swap',
        '{"status":"pending","model":"iPhone"}', 'sent');
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select public.respond_to_swap('a7100000-0000-0000-0000-000000000004'::uuid, false);
select public.assert_true(
  (select payload ->> 'status' = 'rejected' from public.chat_messages
   where id = 'a7100000-0000-0000-0000-000000000004'),
  'seller decline must be stored as rejected');

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select public.expect_sqlstate(
  $sql$update public.chat_messages
        set payload = jsonb_set(payload, '{status}', '"rejected"')
        where id = 'a7100000-0000-0000-0000-000000000002'$sql$,
  '42501',
  'buyer must not answer its own swap');

select public.expect_sqlstate(
  $sql$update public.chat_messages set text = 'rewritten'
        where id = 'a7100000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'sent messages must be immutable');

insert into public.chat_messages (id, thread_id, sender_id, type, payload, status)
values ('a7100000-0000-0000-0000-000000000003',
        'a7000000-0000-0000-0000-000000000001',
        '33333333-3333-3333-3333-333333333333', 'voice',
        '{"path":"a7000000-0000-0000-0000-000000000001/voice.m4a","duration_seconds":5}',
        'sent');
select public.expect_sqlstate(
  $sql$insert into public.chat_messages (thread_id, sender_id, type, payload, status)
        values ('a7000000-0000-0000-0000-000000000001',
                '33333333-3333-3333-3333-333333333333', 'voice',
                '{"path":"other/voice.m4a","duration_seconds":5}', 'sent')$sql$,
  '42501',
  'voice path must belong to the thread');

select public.expect_sqlstate(
  $sql$insert into public.chat_messages (thread_id, sender_id, type, payload, status)
        values ('a7000000-0000-0000-0000-000000000001',
                '33333333-3333-3333-3333-333333333333', 'location',
                '{"latitude":200,"longitude":32}', 'sent')$sql$,
  '42501',
  'invalid coordinates must be rejected');

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
update public.chat_messages set status = 'read'
where id = 'a7100000-0000-0000-0000-000000000001';
select public.assert_true(
  (select status = 'read' from public.chat_messages
   where id = 'a7100000-0000-0000-0000-000000000001'),
  'recipient must be able to advance the receipt status');

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select public.expect_sqlstate(
  $sql$update public.chat_messages set status = 'delivered'
        where id = 'a7100000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'sender must not change its own receipt status');

select set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', true);
select public.expect_sqlstate(
  $sql$insert into public.chat_messages (thread_id, sender_id, text, type, status)
        values ('a7000000-0000-0000-0000-000000000001',
                '44444444-4444-4444-4444-444444444444', 'intruder', 'text', 'sent')$sql$,
  '42501',
  'non-participant must not post into a thread');

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select public.expect_sqlstate(
  $sql$delete from public.chat_messages
        where id = 'a7100000-0000-0000-0000-000000000001'$sql$,
  '42501',
  'messages must not be deleted by participants');

select public.expect_sqlstate(
  $sql$insert into public.chat_threads (id, listing_id, buyer_id, seller_id)
        values ('a7000000-0000-0000-0000-000000000002',
                'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
                '33333333-3333-3333-3333-333333333333',
                '44444444-4444-4444-4444-444444444444')$sql$,
  '42501',
  'thread seller must own the listing');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: feature credits are spent atomically
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
insert into public.feature_credits (user_id, days_available)
values ('11111111-1111-1111-1111-111111111111', 1);
select public.use_feature_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select public.assert_true(
  (select days_available = 0 from public.feature_credits
   where user_id = '11111111-1111-1111-1111-111111111111'),
  'feature credit must be consumed');
select public.assert_true(
  (select count(*) = 1 from public.listing_boosts
   where listing_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'feature credit must create a boost');
select public.expect_sqlstate(
  $sql$select public.use_feature_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')$sql$,
  'P0001',
  'second use must fail without credit');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: public shop profile phone leak and storage buckets
-- ---------------------------------------------------------------------------
select public.assert_true(
  to_regclass('public.public_shop_profiles') is null,
  'the public shop profile view must not exist');

select public.assert_true(
  (select not "public" and file_size_limit = 15728640
      and 'video/quicktime' = any(allowed_mime_types)
   from storage.buckets where id = 'verification-documents'),
  'verification-documents must be private and accept iOS video');

select public.assert_true(
  (select "public" from storage.buckets where id = 'listing-images'),
  'listing-images must remain a public read bucket');

-- ---------------------------------------------------------------------------
-- Round 2: approving a shop application provisions the applicant profile
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_applications
  (id, user_id, shop_name, phone, city, latitude, longitude)
values ('a8000000-0000-0000-0000-000000000001',
        '33333333-3333-3333-3333-333333333333', 'Buyer Shop', '+249900000012',
        'Khartoum', 15.5, 32.5);
update public.shop_applications set verification_status = 'approved'
where id = 'a8000000-0000-0000-0000-000000000001';
select public.assert_true(
  (select is_shop and is_verified_store and shop_verification_status = 'approved'
   from public.profiles where id = '33333333-3333-3333-3333-333333333333'),
  'approving a shop application must provision the shop profile');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_applications
  (id, user_id, shop_name, phone, city, latitude, longitude)
values ('a8000000-0000-0000-0000-000000000002',
        '33333333-3333-3333-3333-333333333333', 'Buyer Shop', '+249900000012',
        'Khartoum', 15.5, 32.5);
update public.shop_applications set verification_status = 'rejected',
  rejection_reason = 'documents'
where id = 'a8000000-0000-0000-0000-000000000002';
select public.assert_true(
  (select not is_shop and shop_verification_status = 'rejected'
   from public.profiles where id = '33333333-3333-3333-3333-333333333333'),
  'rejecting an application must not grant the shop flag');
rollback;

begin;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
insert into public.shop_applications
  (id, user_id, shop_name, phone, city, latitude, longitude)
values ('a8000000-0000-0000-0000-000000000003',
        '33333333-3333-3333-3333-333333333333', 'Buyer Shop', '+249900000012',
        'Khartoum', 15.5, 32.5);
select public.expect_sqlstate(
  $sql$update public.shop_applications set verification_status = 'approved'
        where id = 'a8000000-0000-0000-0000-000000000003'$sql$,
  '42501',
  'non-admin must not approve a shop application');
select public.assert_true(
  (select not is_shop from public.profiles
   where id = '33333333-3333-3333-3333-333333333333'),
  'a failed approval must not provision the shop');
rollback;

begin;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
insert into public.shop_verification_requests
  (id, user_id, shop_name, phone, city)
values ('a8000000-0000-0000-0000-000000000004',
        '33333333-3333-3333-3333-333333333333', 'Buyer Shop', '+249900000012', 'Khartoum');
update public.shop_verification_requests set status = 'approved'
where id = 'a8000000-0000-0000-0000-000000000004';
select public.assert_true(
  (select is_shop and is_verified_store and shop_verification_status = 'approved'
   from public.profiles where id = '33333333-3333-3333-3333-333333333333'),
  'approving a legacy shop request must provision the shop profile');
rollback;

-- ---------------------------------------------------------------------------
-- Round 2: sellers cannot inflate view_count; the view RPC still works
-- ---------------------------------------------------------------------------
begin;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select public.expect_sqlstate(
  $sql$update public.listings set view_count = 999999
        where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$sql$,
  '42501',
  'sellers must not write view_count directly');
rollback;

begin;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
select public.increment_listing_view('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select public.assert_true(
  (select view_count = 1 from public.listings
   where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'the view RPC must still increment the count for a non-seller');
rollback;

select 'ALL SQL SECURITY TESTS PASSED' as result;
