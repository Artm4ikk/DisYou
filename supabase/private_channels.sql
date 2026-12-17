alter table public.channels
  add column if not exists is_private boolean not null default false;

create table if not exists public.channel_members (
  channel_id uuid not null references public.channels(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  added_by uuid default auth.uid() references auth.users(id) on delete set null,
  added_at timestamptz not null default now(),
  primary key (channel_id, user_id)
);
alter table public.channel_members alter column added_by drop not null;
create index if not exists channel_members_user_channel_idx
  on public.channel_members(user_id, channel_id);

alter table public.channel_members enable row level security;
revoke all on public.channel_members from public, anon;
grant select, insert, delete on public.channel_members to authenticated;

create or replace function private.can_manage_channel(p_channel_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.channels c
    join public.community_members m on m.community_id = c.community_id
    where c.id = p_channel_id
      and m.user_id = (select auth.uid())
      and m.role in ('owner', 'moderator')
  );
$$;

create or replace function private.can_access_channel(p_channel_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.channels c
    join public.community_members m
      on m.community_id = c.community_id
     and m.user_id = (select auth.uid())
    where c.id = p_channel_id
      and (
        c.is_private = false
        or m.role in ('owner', 'moderator')
        or exists (
          select 1 from public.channel_members cm
          where cm.channel_id = c.id and cm.user_id = (select auth.uid())
        )
      )
  );
$$;

revoke all on function private.can_manage_channel(uuid) from public, anon, authenticated;
revoke all on function private.can_access_channel(uuid) from public, anon, authenticated;
grant execute on function private.can_manage_channel(uuid) to authenticated;
grant execute on function private.can_access_channel(uuid) to authenticated;

drop policy if exists "Members can view channels" on public.channels;
drop policy if exists "Members can view accessible channels" on public.channels;
create policy "Members can view accessible channels"
on public.channels for select to authenticated
using (private.can_access_channel(id));

drop policy if exists "Managers can update channel privacy" on public.channels;
create policy "Managers can update channel privacy"
on public.channels for update to authenticated
using (private.can_manage_channel(id))
with check (private.can_manage_channel(id));
grant update (is_private) on public.channels to authenticated;

drop policy if exists "Members can view channel messages" on public.messages;
create policy "Members can view channel messages"
on public.messages for select to authenticated
using (private.can_access_channel(channel_id));

drop policy if exists "Members can send channel messages" on public.messages;
create policy "Members can send channel messages"
on public.messages for insert to authenticated
with check (author_id = (select auth.uid()) and private.can_access_channel(channel_id));

drop policy if exists "Channel members can view channel access list" on public.channel_members;
create policy "Channel members can view channel access list"
on public.channel_members for select to authenticated
using (private.can_access_channel(channel_id));

drop policy if exists "Community managers can add channel members" on public.channel_members;
create policy "Community managers can add channel members"
on public.channel_members for insert to authenticated
with check (
  added_by = (select auth.uid())
  and private.can_manage_channel(channel_id)
  and exists (
    select 1 from public.channels c
    join public.community_members m on m.community_id = c.community_id
    where c.id = channel_members.channel_id
      and m.user_id = channel_members.user_id
  )
);

drop policy if exists "Community managers can remove channel members" on public.channel_members;
create policy "Community managers can remove channel members"
on public.channel_members for delete to authenticated
using (private.can_manage_channel(channel_id));

create or replace function private.create_channel_with_privacy_internal(
  p_community_id uuid, p_name text, p_description text, p_is_private boolean
)
returns uuid language plpgsql security definer set search_path = ''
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
  if char_length(clean_name) not between 2 and 40 or clean_name !~ '^[a-z0-9-]+$' then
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
  insert into public.channels(community_id, name, description, created_by, is_private)
  values (p_community_id, clean_name, clean_description, auth.uid(), coalesce(p_is_private, false))
  returning id into new_channel_id;
  return new_channel_id;
end;
$$;

revoke all on function private.create_channel_with_privacy_internal(uuid, text, text, boolean) from public, anon, authenticated;
grant execute on function private.create_channel_with_privacy_internal(uuid, text, text, boolean) to authenticated;

create or replace function public.create_channel_with_privacy(
  p_community_id uuid, p_name text, p_description text default '', p_is_private boolean default false
)
returns uuid language sql security invoker set search_path = ''
as $$
  select private.create_channel_with_privacy_internal(
    p_community_id, p_name, p_description, p_is_private
  );
$$;

revoke all on function public.create_channel_with_privacy(uuid, text, text, boolean) from public, anon;
grant execute on function public.create_channel_with_privacy(uuid, text, text, boolean) to authenticated;

drop policy if exists "Participants can view message reactions" on public.message_reactions;
create policy "Participants can view message reactions"
on public.message_reactions for select to authenticated
using (
  (message_id is not null and exists (
    select 1 from public.messages msg
    where msg.id = message_reactions.message_id
      and private.can_access_channel(msg.channel_id)
  ))
  or
  (direct_message_id is not null and exists (
    select 1 from public.direct_messages msg
    join public.direct_conversations conv on conv.id = msg.conversation_id
    where msg.id = message_reactions.direct_message_id
      and (select auth.uid()) in (conv.user_one, conv.user_two)
  ))
);

drop policy if exists "Users can react in communities" on public.message_reactions;
create policy "Users can react in communities"
on public.message_reactions for insert to authenticated
with check (
  user_id = (select auth.uid())
  and (
    (message_id is not null and exists (
      select 1 from public.messages msg
      where msg.id = message_reactions.message_id
        and private.can_access_channel(msg.channel_id)
    ))
    or
    (direct_message_id is not null and exists (
      select 1 from public.direct_messages msg
      join public.direct_conversations conv on conv.id = msg.conversation_id
      where msg.id = message_reactions.direct_message_id
        and (select auth.uid()) in (conv.user_one, conv.user_two)
    ))
  )
);

create or replace function private.cleanup_channel_members_after_community_leave()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.channel_members cm
  using public.channels c
  where cm.channel_id = c.id
    and c.community_id = old.community_id
    and cm.user_id = old.user_id;
  return old;
end;
$$;
revoke all on function private.cleanup_channel_members_after_community_leave() from public, anon, authenticated;
drop trigger if exists cleanup_channel_members_after_community_leave on public.community_members;
create trigger cleanup_channel_members_after_community_leave
after delete on public.community_members
for each row execute function private.cleanup_channel_members_after_community_leave();
