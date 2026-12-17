create table if not exists public.user_presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now()
);

alter table public.user_presence enable row level security;
revoke all on public.user_presence from public, anon;
grant select, insert, update on public.user_presence to authenticated;

drop policy if exists "Users can view their own and friends presence" on public.user_presence;
create policy "Users can view their own and friends presence"
on public.user_presence for select to authenticated
using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.friendships f
    where (f.user_low = (select auth.uid()) and f.user_high = user_presence.user_id)
       or (f.user_high = (select auth.uid()) and f.user_low = user_presence.user_id)
  )
);

drop policy if exists "Users can publish their own presence" on public.user_presence;
create policy "Users can publish their own presence"
on public.user_presence for insert to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists "Users can update their own presence" on public.user_presence;
create policy "Users can update their own presence"
on public.user_presence for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create table if not exists public.typing_indicators (
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  last_typed_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create index if not exists typing_indicators_last_typed_idx
  on public.typing_indicators(last_typed_at);

alter table public.typing_indicators enable row level security;
revoke all on public.typing_indicators from public, anon;
grant select, insert, update, delete on public.typing_indicators to authenticated;

drop policy if exists "Conversation participants can view typing indicators" on public.typing_indicators;
create policy "Conversation participants can view typing indicators"
on public.typing_indicators for select to authenticated
using (
  exists (
    select 1 from public.direct_conversations c
    where c.id = typing_indicators.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can publish their own typing indicator" on public.typing_indicators;
create policy "Users can publish their own typing indicator"
on public.typing_indicators for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = typing_indicators.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can update their own typing indicator" on public.typing_indicators;
create policy "Users can update their own typing indicator"
on public.typing_indicators for update to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = typing_indicators.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
)
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = typing_indicators.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can clear their own typing indicator" on public.typing_indicators;
create policy "Users can clear their own typing indicator"
on public.typing_indicators for delete to authenticated
using (user_id = (select auth.uid()));

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'user_presence'
    ) then
      alter publication supabase_realtime add table public.user_presence;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'typing_indicators'
    ) then
      alter publication supabase_realtime add table public.typing_indicators;
    end if;
  end if;
end;
$$;
