-- DiscYou friend requests, friendships and one-to-one direct messages.
-- Run after supabase/schema.sql and supabase/community_schema.sql.
-- The same schema is already deployed to the connected Supabase project.

alter table public.profiles
  add column if not exists display_name text,
  add column if not exists avatar_url text;

grant update (username, display_name, avatar_url) on public.profiles to authenticated;

create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint friend_requests_not_self check (sender_id <> receiver_id),
  constraint friend_requests_sender_receiver_unique unique (sender_id, receiver_id)
);

create table if not exists public.friendships (
  user_low uuid not null references auth.users(id) on delete cascade,
  user_high uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_low, user_high),
  constraint friendships_ordered check (user_low < user_high)
);

create table if not exists public.direct_conversations (
  id uuid primary key default gen_random_uuid(),
  user_one uuid not null references auth.users(id) on delete cascade,
  user_two uuid not null references auth.users(id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint direct_conversations_distinct_users check (user_one < user_two),
  constraint direct_conversations_pair_unique unique (user_one, user_two)
);

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  sender_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  content text not null check (char_length(btrim(content)) between 1 and 4000),
  created_at timestamptz not null default now()
);

create index if not exists friend_requests_receiver_status_idx
  on public.friend_requests(receiver_id, status, created_at desc);
create index if not exists friend_requests_sender_status_idx
  on public.friend_requests(sender_id, status, created_at desc);
create index if not exists friendships_user_high_idx on public.friendships(user_high);
create index if not exists direct_messages_conversation_created_idx
  on public.direct_messages(conversation_id, created_at desc);

alter table public.friend_requests enable row level security;
alter table public.friendships enable row level security;
alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;

drop policy if exists "Participants can view friend requests" on public.friend_requests;
create policy "Participants can view friend requests"
on public.friend_requests for select to authenticated
using (sender_id = (select auth.uid()) or receiver_id = (select auth.uid()));

drop policy if exists "Users can send friend requests" on public.friend_requests;
create policy "Users can send friend requests"
on public.friend_requests for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and sender_id <> receiver_id
  and status = 'pending'
  and not exists (
    select 1 from public.friendships f
    where f.user_low = least(sender_id, receiver_id)
      and f.user_high = greatest(sender_id, receiver_id)
  )
);

drop policy if exists "Recipients can respond to friend requests" on public.friend_requests;
create policy "Recipients can respond to friend requests"
on public.friend_requests for update to authenticated
using (receiver_id = (select auth.uid()) and status = 'pending')
with check (receiver_id = (select auth.uid()) and status in ('accepted','declined'));

drop policy if exists "Senders can cancel pending friend requests" on public.friend_requests;
create policy "Senders can cancel pending friend requests"
on public.friend_requests for delete to authenticated
using (sender_id = (select auth.uid()) and status = 'pending');

drop policy if exists "Friends can view their friendship" on public.friendships;
create policy "Friends can view their friendship"
on public.friendships for select to authenticated
using (user_low = (select auth.uid()) or user_high = (select auth.uid()));

create or replace function private.add_friendship_after_accept()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.status = 'accepted' and old.status = 'pending' then
    insert into public.friendships(user_low, user_high)
    values (least(new.sender_id, new.receiver_id), greatest(new.sender_id, new.receiver_id))
    on conflict do nothing;
  end if;
  return new;
end;
$$;
revoke all on function private.add_friendship_after_accept() from public, anon, authenticated;

create or replace function private.guard_friend_request_update()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  if new.id <> old.id
     or new.sender_id <> old.sender_id
     or new.receiver_id <> old.receiver_id
     or new.created_at <> old.created_at then
    raise exception 'Friend request participants and identity cannot be changed';
  end if;
  if old.status <> 'pending' or new.status not in ('accepted','declined') then
    raise exception 'Only pending requests can be accepted or declined';
  end if;
  return new;
end;
$$;
revoke all on function private.guard_friend_request_update() from public, anon, authenticated;

drop trigger if exists guard_friend_request_update on public.friend_requests;
create trigger guard_friend_request_update
before update on public.friend_requests
for each row execute function private.guard_friend_request_update();

drop trigger if exists friend_request_accept_creates_friendship on public.friend_requests;
create trigger friend_request_accept_creates_friendship
after update of status on public.friend_requests
for each row execute function private.add_friendship_after_accept();

drop policy if exists "Friends can view direct conversations" on public.direct_conversations;
create policy "Friends can view direct conversations"
on public.direct_conversations for select to authenticated
using ((select auth.uid()) in (user_one, user_two));

drop policy if exists "Users can create conversations with friends" on public.direct_conversations;
create policy "Users can create conversations with friends"
on public.direct_conversations for insert to authenticated
with check (
  created_by = (select auth.uid())
  and (select auth.uid()) in (user_one, user_two)
  and exists (
    select 1 from public.friendships f
    where f.user_low = least(user_one, user_two)
      and f.user_high = greatest(user_one, user_two)
  )
);

drop policy if exists "Participants can view direct messages" on public.direct_messages;
create policy "Participants can view direct messages"
on public.direct_messages for select to authenticated
using (
  exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Participants can send direct messages" on public.direct_messages;
create policy "Participants can send direct messages"
on public.direct_messages for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

grant select, insert, update, delete on public.friend_requests to authenticated;
grant select on public.friendships to authenticated;
grant select, insert on public.direct_conversations to authenticated;
grant select, insert on public.direct_messages to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'direct_messages'
     ) then
    alter publication supabase_realtime add table public.direct_messages;
  end if;
end;
$$;
