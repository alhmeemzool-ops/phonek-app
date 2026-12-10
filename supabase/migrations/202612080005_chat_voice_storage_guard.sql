-- PhoneK: make chat-voice storage policies fail closed on malformed paths.
--
-- The policies cast the first folder to uuid directly. A path such as
-- chat-voice/not-a-uuid/file.m4a raises invalid_text_representation instead of
-- denying access. CASE guarantees the cast only runs for UUID-shaped folders.

drop policy if exists chat_voice_upload on storage.objects;
create policy chat_voice_upload on storage.objects
for insert to authenticated
with check (
  bucket_id = 'chat-voice'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then exists (
      select 1 from public.chat_threads t
      where t.id = ((storage.foldername(name))[1])::uuid
        and (t.buyer_id = auth.uid() or t.seller_id = auth.uid())
    )
    else false
  end
);

drop policy if exists chat_voice_read on storage.objects;
create policy chat_voice_read on storage.objects
for select to authenticated
using (
  bucket_id = 'chat-voice'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then exists (
      select 1 from public.chat_threads t
      where t.id = ((storage.foldername(name))[1])::uuid
        and (t.buyer_id = auth.uid() or t.seller_id = auth.uid())
    )
    else false
  end
);
