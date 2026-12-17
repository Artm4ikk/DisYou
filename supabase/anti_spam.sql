create index if not exists messages_author_channel_created_idx
  on public.messages(author_id, channel_id, created_at desc);
create index if not exists direct_messages_sender_conversation_created_idx
  on public.direct_messages(sender_id, conversation_id, created_at desc);

create or replace function private.guard_message_spam()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  current_user_id uuid;
  recent_count integer;
  duplicate_count integer;
  scope_id text;
begin
  current_user_id := (select auth.uid());
  if current_user_id is null then return new; end if;

  if tg_table_name = 'messages' then
    scope_id := new.channel_id::text;
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtext(current_user_id::text),
      pg_catalog.hashtext(scope_id)
    );
    select count(*) into recent_count
    from public.messages m
    where m.author_id = current_user_id
      and m.channel_id = new.channel_id
      and m.created_at > pg_catalog.now() - interval '10 seconds';
    select count(*) into duplicate_count
    from public.messages m
    where m.author_id = current_user_id
      and m.channel_id = new.channel_id
      and m.content = new.content
      and m.created_at > pg_catalog.now() - interval '30 seconds';
  else
    scope_id := new.conversation_id::text;
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtext(current_user_id::text),
      pg_catalog.hashtext(scope_id)
    );
    select count(*) into recent_count
    from public.direct_messages m
    where m.sender_id = current_user_id
      and m.conversation_id = new.conversation_id
      and m.created_at > pg_catalog.now() - interval '10 seconds';
    select count(*) into duplicate_count
    from public.direct_messages m
    where m.sender_id = current_user_id
      and m.conversation_id = new.conversation_id
      and m.content = new.content
      and m.created_at > pg_catalog.now() - interval '30 seconds';
  end if;

  if recent_count >= 8 then
    raise exception 'Слишком много сообщений. Подожди немного и попробуй снова.'
      using errcode = 'P0001';
  end if;
  if duplicate_count >= 3 then
    raise exception 'Одинаковое сообщение отправлено слишком много раз.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.guard_message_spam() from public, anon, authenticated;

drop trigger if exists messages_guard_spam on public.messages;
create trigger messages_guard_spam
before insert on public.messages
for each row execute function private.guard_message_spam();

drop trigger if exists direct_messages_guard_spam on public.direct_messages;
create trigger direct_messages_guard_spam
before insert on public.direct_messages
for each row execute function private.guard_message_spam();
