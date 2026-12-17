insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('community-emojis','community-emojis',false,1048576,
  array['image/png','image/jpeg','image/webp','image/gif']::text[])
on conflict (id) do update
set public = false, file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create or replace function private.can_manage_community(p_community_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.community_members m
    where m.community_id = p_community_id
      and m.user_id = (select auth.uid())
      and m.role in ('owner','moderator')
  );
$$;
revoke all on function private.can_manage_community(uuid) from public, anon, authenticated;
grant execute on function private.can_manage_community(uuid) to authenticated;

create table if not exists public.community_emojis (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  shortcode text not null check (shortcode ~ '^[a-z0-9_]{2,14}$'),
  storage_path text not null unique,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (community_id, shortcode)
);
create index if not exists community_emojis_community_created_idx
  on public.community_emojis(community_id, created_at);

alter table public.community_emojis enable row level security;
revoke all on public.community_emojis from public, anon;
grant select, insert, delete on public.community_emojis to authenticated;

drop policy if exists "Community members can view custom emojis" on public.community_emojis;
create policy "Community members can view custom emojis"
on public.community_emojis for select to authenticated
using (private.is_community_member(community_id));

drop policy if exists "Community managers can add custom emojis" on public.community_emojis;
create policy "Community managers can add custom emojis"
on public.community_emojis for insert to authenticated
with check (created_by = (select auth.uid()) and private.can_manage_community(community_id));

drop policy if exists "Community managers can delete custom emojis" on public.community_emojis;
create policy "Community managers can delete custom emojis"
on public.community_emojis for delete to authenticated
using (private.can_manage_community(community_id));

drop policy if exists "Community members can view custom emoji files" on storage.objects;
create policy "Community members can view custom emoji files"
on storage.objects for select to authenticated
using (bucket_id = 'community-emojis' and private.is_community_member((storage.foldername(name))[1]::uuid));

drop policy if exists "Community managers can upload custom emoji files" on storage.objects;
create policy "Community managers can upload custom emoji files"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'community-emojis'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and private.can_manage_community((storage.foldername(name))[1]::uuid)
);

drop policy if exists "Community managers can delete custom emoji files" on storage.objects;
create policy "Community managers can delete custom emoji files"
on storage.objects for delete to authenticated
using (
  bucket_id = 'community-emojis'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and private.can_manage_community((storage.foldername(name))[1]::uuid)
);
