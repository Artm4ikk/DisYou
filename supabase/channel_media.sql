insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'channel-media','channel-media',false,52428800,
  array[
    'image/jpeg','image/png','image/webp',
    'video/mp4','video/quicktime','video/webm',
    'application/pdf','text/plain','text/csv','application/zip',
    'application/msword','application/vnd.ms-excel','application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation'
  ]::text[]
)
on conflict (id) do update
set public = false, file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Channel members can read channel media" on storage.objects;
create policy "Channel members can read channel media"
on storage.objects for select to authenticated
using (bucket_id = 'channel-media' and private.can_access_channel((storage.foldername(name))[1]::uuid));

drop policy if exists "Channel members can upload channel media" on storage.objects;
create policy "Channel members can upload channel media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'channel-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and private.can_access_channel((storage.foldername(name))[1]::uuid)
);

drop policy if exists "Uploaders can delete their channel media" on storage.objects;
create policy "Uploaders can delete their channel media"
on storage.objects for delete to authenticated
using (
  bucket_id = 'channel-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and private.can_access_channel((storage.foldername(name))[1]::uuid)
);
