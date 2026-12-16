-- DiscYou community, channel and realtime text-message schema.
-- Run after supabase/schema.sql in Supabase SQL Editor.
-- Safe to run more than once.

create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 64),
  description text not null default '' check (char_length(description) <= 500),
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'moderator', 'member')),
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table if not exists public.channels (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  name text not null check (name ~ '^[a-z0-9-]{2,40}$'),
  description text not null default '' check (char_length(description) <= 300),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (community_id, name)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  channel_id uuid not null references public.channels(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 4000),
  created_at timestamptz not null default now()
);

create index if not exists communities_owner_idx on public.communities(owner_id);
create index if not exists community_members_user_idx on public.community_members(user_id);
create index if not exists channels_community_idx on public.channels(community_id);
create index if not exists messages_channel_created_idx on public.messages(channel_id, created_at desc);
create index if not exists channels_created_by_idx on public.channels(created_by);
create index if not exists messages_author_idx on public.messages(author_id);

alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.channels enable row level security;
alter table public.messages enable row level security;

-- Keep the membership-check helper outside the exposed public API schema.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create or replace function private.is_community_member(p_community_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.community_members m
    where m.community_id = p_community_id
      and m.user_id = (select auth.uid())
  );
$function$;

revoke all on function private.is_community_member(uuid) from public;
revoke all on function private.is_community_member(uuid) from anon;
grant execute on function private.is_community_member(uuid) to authenticated;

drop policy if exists "Members can view their communities" on public.communities;
create policy "Members can view their communities"
on public.communities for select to authenticated
using (private.is_community_member(id));

drop policy if exists "Members can view community membership" on public.community_members;
create policy "Members can view community membership"
on public.community_members for select to authenticated
using (private.is_community_member(community_id));

drop policy if exists "Members can view channels" on public.channels;
create policy "Members can view channels"
on public.channels for select to authenticated
using (private.is_community_member(community_id));

drop policy if exists "Members can view channel messages" on public.messages;
create policy "Members can view channel messages"
on public.messages for select to authenticated
using (
  exists (
    select 1
    from public.channels c
    where c.id = messages.channel_id
      and private.is_community_member(c.community_id)
  )
);

drop policy if exists "Members can send channel messages" on public.messages;
create policy "Members can send channel messages"
on public.messages for insert to authenticated
with check (
  author_id = (select auth.uid())
  and exists (
    select 1
    from public.channels c
    where c.id = messages.channel_id
      and private.is_community_member(c.community_id)
  )
);

drop policy if exists "Authors and moderators can delete messages" on public.messages;
create policy "Authors and moderators can delete messages"
on public.messages for delete to authenticated
using (
  author_id = (select auth.uid())
  or exists (
    select 1
    from public.channels c
    join public.community_members m on m.community_id = c.community_id
    where c.id = messages.channel_id
      and m.user_id = (select auth.uid())
      and m.role in ('owner', 'moderator')
  )
);

drop function if exists public.is_community_member(uuid);


create or replace function private.create_community_internal(p_name text, p_description text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_community_id uuid;
  clean_name text;
  clean_description text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  clean_name := trim(coalesce(p_name, ''));
  clean_description := trim(coalesce(p_description, ''));
  if char_length(clean_name) not between 2 and 64 then
    raise exception 'Community name must be 2 to 64 characters';
  end if;
  if char_length(clean_description) > 500 then
    raise exception 'Community description must be at most 500 characters';
  end if;
  insert into public.communities(name, description, owner_id)
  values (clean_name, clean_description, auth.uid())
  returning id into new_community_id;
  insert into public.community_members(community_id, user_id, role)
  values (new_community_id, auth.uid(), 'owner');
  insert into public.channels(community_id, name, description, created_by)
  values (new_community_id, 'general', 'Главный канал сообщества', auth.uid());
  return new_community_id;
end;
$$;

create or replace function private.create_channel_internal(
  p_community_id uuid, p_name text, p_description text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_channel_id uuid;
  clean_name text;
  clean_description text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_community_id is null then raise exception 'Community is required'; end if;
  clean_name := lower(trim(coalesce(p_name, '')));
  clean_description := trim(coalesce(p_description, ''));
  if char_length(clean_name) not between 2 and 40
     or clean_name !~ '^[a-z0-9-]+$' then
    raise exception 'Channel name must be 2 to 40 characters using letters, numbers or hyphens';
  end if;
  if char_length(clean_description) > 300 then
    raise exception 'Channel description must be at most 300 characters';
  end if;
  if not exists (
    select 1 from public.community_members m
    where m.community_id = p_community_id
      and m.user_id = auth.uid()
      and m.role in ('owner', 'moderator')
  ) then
    raise exception 'Only community moderators can create channels';
  end if;
  insert into public.channels(community_id, name, description, created_by)
  values (p_community_id, clean_name, clean_description, auth.uid())
  returning id into new_channel_id;
  return new_channel_id;
end;
$$;

revoke all on function private.create_community_internal(text, text) from public, anon;
revoke all on function private.create_channel_internal(uuid, text, text) from public, anon;
grant execute on function private.create_community_internal(text, text) to authenticated;
grant execute on function private.create_channel_internal(uuid, text, text) to authenticated;

create or replace function public.create_community(p_name text, p_description text default '')
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.create_community_internal(p_name, p_description);
$$;

create or replace function public.create_channel(
  p_community_id uuid, p_name text, p_description text default ''
)
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.create_channel_internal(p_community_id, p_name, p_description);
$$;

revoke all on function public.create_community(text, text) from public;
revoke all on function public.create_community(text, text) from anon;
revoke all on function public.create_channel(uuid, text, text) from public;
revoke all on function public.create_channel(uuid, text, text) from anon;
grant execute on function public.create_community(text, text) to authenticated;
grant execute on function public.create_channel(uuid, text, text) to authenticated;

grant select on public.communities, public.community_members, public.channels, public.messages to authenticated;
grant insert on public.community_members to authenticated;
grant insert, delete on public.messages to authenticated;

-- Enable Supabase Realtime delivery for messages; ignore if already included.
do $$
begin
  alter publication supabase_realtime add table public.messages;
exception
  when duplicate_object then null;
  when undefined_object then null;
end;
$$;
