-- DiscYou online/offline presence
-- A user is considered online while their last heartbeat is newer than 2 minutes.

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

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'user_presence'
     ) then
    alter publication supabase_realtime add table public.user_presence;
  end if;
end;
$$;
