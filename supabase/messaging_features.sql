-- DiscYou messaging upgrades: replies, edits and reactions.
-- Safe additive migration. Existing messages and conversations are preserved.

alter table public.messages
  add column if not exists edited_at timestamptz,
  add column if not exists reply_to_id uuid
    references public.messages(id) on delete set null;

alter table public.direct_messages
  add column if not exists edited_at timestamptz,
  add column if not exists reply_to_id uuid
    references public.direct_messages(id) on delete set null;

create index if not exists messages_reply_to_idx
  on public.messages(reply_to_id) where reply_to_id is not null;
create index if not exists direct_messages_reply_to_idx
  on public.direct_messages(reply_to_id) where reply_to_id is not null;

create or replace function private.set_message_edited_at()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  new.edited_at := pg_catalog.now();
  return new;
end;
$$;

revoke all on function private.set_message_edited_at() from public, anon, authenticated;

drop trigger if exists messages_set_edited_at on public.messages;
create trigger messages_set_edited_at
before update of content on public.messages
for each row
when (old.content is distinct from new.content)
execute function private.set_message_edited_at();

drop trigger if exists direct_messages_set_edited_at on public.direct_messages;
create trigger direct_messages_set_edited_at
before update of content on public.direct_messages
for each row
when (old.content is distinct from new.content)
execute function private.set_message_edited_at();

drop policy if exists "Authors can edit their channel messages" on public.messages;
create policy "Authors can edit their channel messages"
on public.messages for update to authenticated
using (author_id = (select auth.uid()))
with check (author_id = (select auth.uid()));

drop policy if exists "Senders can edit their direct messages" on public.direct_messages;
create policy "Senders can edit their direct messages"
on public.direct_messages for update to authenticated
using (sender_id = (select auth.uid()))
with check (sender_id = (select auth.uid()));

drop policy if exists "Senders can delete their direct messages" on public.direct_messages;
create policy "Senders can delete their direct messages"
on public.direct_messages for delete to authenticated
using (sender_id = (select auth.uid()));

grant update (content) on public.messages to authenticated;
grant update (content) on public.direct_messages to authenticated;
grant delete on public.direct_messages to authenticated;

create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid references public.messages(id) on delete cascade,
  direct_message_id uuid references public.direct_messages(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 16),
  created_at timestamptz not null default now(),
  constraint message_reactions_one_target
    check (num_nonnulls(message_id, direct_message_id) = 1)
);

create unique index if not exists message_reactions_channel_unique
  on public.message_reactions(message_id, user_id, emoji)
  where message_id is not null;
create unique index if not exists message_reactions_direct_unique
  on public.message_reactions(direct_message_id, user_id, emoji)
  where direct_message_id is not null;
create index if not exists message_reactions_channel_message_idx
  on public.message_reactions(message_id) where message_id is not null;
create index if not exists message_reactions_direct_message_idx
  on public.message_reactions(direct_message_id) where direct_message_id is not null;

alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from public, anon;
grant select, insert, delete on public.message_reactions to authenticated;

drop policy if exists "Community members can view channel reactions" on public.message_reactions;
drop policy if exists "Conversation participants can view direct reactions" on public.message_reactions;
create policy "Participants can view message reactions"
on public.message_reactions for select to authenticated
using (
  (message_id is not null and exists (
    select 1
    from public.messages msg
    join public.channels ch on ch.id = msg.channel_id
    where msg.id = message_reactions.message_id
      and private.is_community_member(ch.community_id)
  ))
  or
  (direct_message_id is not null and exists (
    select 1
    from public.direct_messages msg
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
      select 1
      from public.messages msg
      join public.channels ch on ch.id = msg.channel_id
      where msg.id = message_reactions.message_id
        and private.is_community_member(ch.community_id)
    ))
    or
    (direct_message_id is not null and exists (
      select 1
      from public.direct_messages msg
      join public.direct_conversations conv on conv.id = msg.conversation_id
      where msg.id = message_reactions.direct_message_id
        and (select auth.uid()) in (conv.user_one, conv.user_two)
    ))
  )
);

drop policy if exists "Users can remove their own reactions" on public.message_reactions;
create policy "Users can remove their own reactions"
on public.message_reactions for delete to authenticated
using (user_id = (select auth.uid()));

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'message_reactions'
     ) then
    alter publication supabase_realtime add table public.message_reactions;
  end if;
end;
$$;

drop policy if exists "Authors can delete their channel messages" on public.messages;
create policy "Authors can delete their channel messages"
on public.messages for delete to authenticated
using (author_id = (select auth.uid()));
grant delete on public.messages to authenticated;
