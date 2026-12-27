-- Private, server-authorized distribution of PhoneK owner updates.
-- No client role receives direct Storage access; only the Edge Function's
-- service-role client can read this bucket and mint short-lived signed URLs.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'phonek-owner-updates',
  'phonek-owner-updates',
  false,
  104857600,
  array['application/json', 'application/vnd.android.package-archive', 'application/octet-stream']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Intentionally do not create storage.objects policies for anon/authenticated.
-- service_role access is provided by Supabase's privileged server role.
