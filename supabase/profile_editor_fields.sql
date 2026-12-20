alter table public.profiles
  add column if not exists bio text not null default '',
  add column if not exists banner_url text,
  add column if not exists profile_color text not null default '#9B5CFF',
  add column if not exists social_links jsonb not null default '{}'::jsonb;

grant update (bio, banner_url, profile_color, social_links) on public.profiles to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-banners', 'profile-banners', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users can upload their own profile banners" on storage.objects;
create policy "Users can upload their own profile banners"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'profile-banners'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);
