create table if not exists public.direct_conversation_preferences (
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  wallpaper_key text not null default 'ultraviolet'
    check (wallpaper_key in ('ultraviolet','midnight','ocean','rose','forest')),
  updated_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

alter table public.direct_conversation_preferences enable row level security;
revoke all on public.direct_conversation_preferences from public, anon;
grant select, insert, update, delete on public.direct_conversation_preferences to authenticated;

drop policy if exists "Users can view their own chat preferences" on public.direct_conversation_preferences;
create policy "Users can view their own chat preferences"
on public.direct_conversation_preferences for select to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = direct_conversation_preferences.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can create their own chat preferences" on public.direct_conversation_preferences;
create policy "Users can create their own chat preferences"
on public.direct_conversation_preferences for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = direct_conversation_preferences.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can update their own chat preferences" on public.direct_conversation_preferences;
create policy "Users can update their own chat preferences"
on public.direct_conversation_preferences for update to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = direct_conversation_preferences.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
)
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = direct_conversation_preferences.conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Users can delete their own chat preferences" on public.direct_conversation_preferences;
create policy "Users can delete their own chat preferences"
on public.direct_conversation_preferences for delete to authenticated
using (user_id = (select auth.uid()));
