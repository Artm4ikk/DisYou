-- Incremental features for existing DiscYou direct messages.
-- Run in Supabase SQL Editor after direct_messages_schema.sql.

alter table public.direct_messages
  add column if not exists pinned_at timestamptz,
  add column if not exists pinned_by uuid references auth.users(id) on delete set null;

drop policy if exists "Participants can pin direct messages" on public.direct_messages;
create policy "Participants can pin direct messages"
on public.direct_messages for update to authenticated
using (
  exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
)
with check (
  exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

drop policy if exists "Senders can delete their direct messages" on public.direct_messages;
create policy "Senders can delete their direct messages"
on public.direct_messages for delete to authenticated
using (
  sender_id = (select auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id = conversation_id
      and (select auth.uid()) in (c.user_one, c.user_two)
  )
);

grant update (pinned_at, pinned_by) on public.direct_messages to authenticated;
grant delete on public.direct_messages to authenticated;

-- Required by the push-notification Edge Function when it looks up device tokens.
grant select, delete on table public.push_tokens to service_role;
