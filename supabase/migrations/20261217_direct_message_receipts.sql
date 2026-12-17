alter table public.direct_messages
  add column if not exists delivered_at timestamptz,
  add column if not exists read_at timestamptz;

create or replace function public.mark_direct_messages_delivered(p_conversation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.direct_conversations c where c.id = p_conversation_id and auth.uid() in (c.user_one, c.user_two)) then
    raise exception 'not a conversation participant';
  end if;
  update public.direct_messages set delivered_at = coalesce(delivered_at, now())
  where conversation_id = p_conversation_id and sender_id <> auth.uid() and delivered_at is null;
end;
$$;

create or replace function public.mark_direct_messages_read(p_conversation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.direct_conversations c where c.id = p_conversation_id and auth.uid() in (c.user_one, c.user_two)) then
    raise exception 'not a conversation participant';
  end if;
  update public.direct_messages set delivered_at = coalesce(delivered_at, now()), read_at = coalesce(read_at, now())
  where conversation_id = p_conversation_id and sender_id <> auth.uid() and read_at is null;
end;
$$;

revoke all on function public.mark_direct_messages_delivered(uuid) from public;
revoke all on function public.mark_direct_messages_read(uuid) from public;
grant execute on function public.mark_direct_messages_delivered(uuid) to authenticated;
grant execute on function public.mark_direct_messages_read(uuid) to authenticated;

create index if not exists direct_messages_conversation_read_idx on public.direct_messages (conversation_id, read_at) where read_at is null;
