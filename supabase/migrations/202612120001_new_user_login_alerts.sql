-- Distinguish first account creation from later successful logins.
alter table public.login_events
  add column if not exists is_new_user boolean not null default false;

create index if not exists login_events_new_user_created_at_idx
  on public.login_events (created_at desc)
  where is_new_user = true and success = true;
