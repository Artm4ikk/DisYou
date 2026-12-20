-- Per-user hiding for direct conversations plus explicit delete-for-everyone.
create table if not exists public.direct_conversation_user_state (
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
alter table public.direct_conversation_user_state enable row level security;
drop policy if exists "Users can view their own direct conversation state" on public.direct_conversation_user_state;
create policy "Users can view their own direct conversation state" on public.direct_conversation_user_state for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "Users can hide their own direct conversations" on public.direct_conversation_user_state;
create policy "Users can hide their own direct conversations" on public.direct_conversation_user_state for insert to authenticated with check ((select auth.uid()) = user_id and exists (select 1 from public.direct_conversations c where c.id = conversation_id and (select auth.uid()) in (c.user_one, c.user_two)));
drop policy if exists "Users can update their own direct conversation state" on public.direct_conversation_user_state;
create policy "Users can update their own direct conversation state" on public.direct_conversation_user_state for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
drop policy if exists "Users can restore their own direct conversations" on public.direct_conversation_user_state;
create policy "Users can restore their own direct conversations" on public.direct_conversation_user_state for delete to authenticated using ((select auth.uid()) = user_id);
grant select, insert, update, delete on public.direct_conversation_user_state to authenticated;
drop policy if exists "Participants can delete direct conversations for everyone" on public.direct_conversations;
create policy "Participants can delete direct conversations for everyone" on public.direct_conversations for delete to authenticated using ((select auth.uid()) in (user_one, user_two));

grant delete on public.direct_conversations to authenticated;

drop policy if exists "Users can update their own direct conversation state" on public.direct_conversation_user_state;
create policy "Users can update their own direct conversation state"
on public.direct_conversation_user_state for update to authenticated
using ((select auth.uid()) = user_id)
with check (
  (select auth.uid()) = user_id
  and exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);
create index if not exists direct_conversation_user_state_user_hidden_idx
  on public.direct_conversation_user_state(user_id, hidden_at desc);
