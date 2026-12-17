create table if not exists public.channel_typing_indicators (
  channel_id uuid not null references public.channels(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  last_typed_at timestamptz not null default now(),
  primary key (channel_id, user_id)
);
create index if not exists channel_typing_last_typed_idx
  on public.channel_typing_indicators(last_typed_at);

alter table public.channel_typing_indicators enable row level security;
revoke all on public.channel_typing_indicators from public, anon;
grant select, insert, update, delete on public.channel_typing_indicators to authenticated;

drop policy if exists "Channel members can view typing indicators" on public.channel_typing_indicators;
create policy "Channel members can view typing indicators"
on public.channel_typing_indicators for select to authenticated
using (private.can_access_channel(channel_id));

drop policy if exists "Users can publish channel typing indicators" on public.channel_typing_indicators;
create policy "Users can publish channel typing indicators"
on public.channel_typing_indicators for insert to authenticated
with check (user_id = (select auth.uid()) and private.can_access_channel(channel_id));

drop policy if exists "Users can update channel typing indicators" on public.channel_typing_indicators;
create policy "Users can update channel typing indicators"
on public.channel_typing_indicators for update to authenticated
using (user_id = (select auth.uid()) and private.can_access_channel(channel_id))
with check (user_id = (select auth.uid()) and private.can_access_channel(channel_id));

drop policy if exists "Users can clear their channel typing indicators" on public.channel_typing_indicators;
create policy "Users can clear their channel typing indicators"
on public.channel_typing_indicators for delete to authenticated
using (user_id = (select auth.uid()));

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'channel_typing_indicators'
     ) then
    alter publication supabase_realtime add table public.channel_typing_indicators;
  end if;
end;
$$;
