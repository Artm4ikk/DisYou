insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'user-cloud','user-cloud',false,104857600,
  array[
    'image/jpeg','image/png','image/webp',
    'video/mp4','video/quicktime','video/webm',
    'application/pdf','text/plain','text/csv','text/markdown','application/json',
    'application/zip','application/rtf','application/msword','application/vnd.ms-excel',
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

create table if not exists public.user_cloud_files (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  file_name text not null check (char_length(file_name) between 1 and 255),
  storage_path text not null unique,
  mime_type text not null,
  file_size bigint not null check (file_size between 1 and 104857600),
  created_at timestamptz not null default now()
);
create index if not exists user_cloud_files_user_created_idx
  on public.user_cloud_files(user_id, created_at desc);

alter table public.user_cloud_files enable row level security;
revoke all on public.user_cloud_files from public, anon;
grant select, insert, update, delete on public.user_cloud_files to authenticated;

drop policy if exists "Users can view their cloud files" on public.user_cloud_files;
create policy "Users can view their cloud files"
on public.user_cloud_files for select to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "Users can upload their cloud files" on public.user_cloud_files;
create policy "Users can upload their cloud files"
on public.user_cloud_files for insert to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists "Users can update their cloud files" on public.user_cloud_files;
create policy "Users can update their cloud files"
on public.user_cloud_files for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists "Users can delete their cloud files" on public.user_cloud_files;
create policy "Users can delete their cloud files"
on public.user_cloud_files for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "Users can read their private cloud objects" on storage.objects;
create policy "Users can read their private cloud objects"
on storage.objects for select to authenticated
using (bucket_id = 'user-cloud' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Users can upload their private cloud objects" on storage.objects;
create policy "Users can upload their private cloud objects"
on storage.objects for insert to authenticated
with check (bucket_id = 'user-cloud' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Users can delete their private cloud objects" on storage.objects;
create policy "Users can delete their private cloud objects"
on storage.objects for delete to authenticated
using (bucket_id = 'user-cloud' and (storage.foldername(name))[1] = (select auth.uid())::text);
