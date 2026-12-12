-- Make first-account events idempotent across phone OTP and OAuth callbacks.
alter table public.login_events
  add column if not exists email text;

create unique index if not exists login_events_one_new_user_event_idx
  on public.login_events (user_id)
  where user_id is not null and success = true and is_new_user = true;
