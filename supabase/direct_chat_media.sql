insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'direct-chat-media',
  'direct-chat-media',
  false,
  52428800,
  array[
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'audio/mp4',
    'application/pdf',
    'text/plain',
    'text/csv',
    'text/markdown',
    'application/json',
    'application/zip',
    'application/rtf',
    'application/msword',
    'application/vnd.ms-excel',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation'
  ]::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Conversation members can read chat media" on storage.objects;
create policy "Conversation members can read chat media"
on storage.objects for select to authenticated
using (
  bucket_id = 'direct-chat-media'
  and exists (
    select 1
    from public.direct_conversations c
    where c.id::text = (storage.foldername(name))[1]
      and (c.user_one = (select auth.uid()) or c.user_two = (select auth.uid()))
  )
);

drop policy if exists "Conversation members can upload own chat media" on storage.objects;
create policy "Conversation members can upload own chat media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'direct-chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1
    from public.direct_conversations c
    where c.id::text = (storage.foldername(name))[1]
      and (c.user_one = (select auth.uid()) or c.user_two = (select auth.uid()))
  )
);
drop policy if exists "Users can delete their own chat images" on storage.objects;
create policy "Users can delete their own chat images"
on storage.objects for delete to authenticated
using (
  bucket_id = 'direct-chat-images'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1
    from public.direct_conversations c
    where c.id::text = (storage.foldername(name))[1]
      and (c.user_one = (select auth.uid()) or c.user_two = (select auth.uid()))
  )
);

drop policy if exists "Users can delete their own chat media" on storage.objects;
create policy "Users can delete their own chat media"
on storage.objects for delete to authenticated
using (
  bucket_id = 'direct-chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1
    from public.direct_conversations c
    where c.id::text = (storage.foldername(name))[1]
      and (c.user_one = (select auth.uid()) or c.user_two = (select auth.uid()))
  )
);
