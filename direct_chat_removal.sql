-- DiscYou: direct chat, friend and own message removal.
create or replace function public.delete_direct_chat(p_conversation_id uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return false; end if;
  delete from public.direct_conversations where id = p_conversation_id and (user_one = auth.uid() or user_two = auth.uid());
  return found;
end;
$$;
revoke all on function public.delete_direct_chat(uuid) from public;
grant execute on function public.delete_direct_chat(uuid) to authenticated;
create or replace function public.remove_friend(p_friend_id uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_friend_id is null then return false; end if;
  delete from public.friendships where (user_low = auth.uid() and user_high = p_friend_id) or (user_high = auth.uid() and user_low = p_friend_id);
  return found;
end;
$$;
revoke all on function public.remove_friend(uuid) from public;
grant execute on function public.remove_friend(uuid) to authenticated;
create or replace function public.delete_own_direct_message(p_message_id uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return false; end if;
  delete from public.direct_messages where id = p_message_id and sender_id = auth.uid();
  return found;
end;
$$;
revoke all on function public.delete_own_direct_message(uuid) from public;
grant execute on function public.delete_own_direct_message(uuid) to authenticated;
