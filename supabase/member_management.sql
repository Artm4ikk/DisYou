-- Add a username-based member management RPC for community owners and moderators.
create or replace function private.add_community_member_by_username(
  p_community_id uuid,
  p_username text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_role text;
  target_user_id uuid;
  clean_username text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  clean_username := lower(trim(both '@' from trim(coalesce(p_username, ''))));
  if clean_username !~ '^[a-z0-9_]{3,24}$' then
    raise exception 'Введите корректный @username';
  end if;
  select m.role into actor_role
  from public.community_members m
  where m.community_id = p_community_id and m.user_id = auth.uid();
  if actor_role is null or actor_role not in ('owner', 'moderator') then
    raise exception 'Только владелец или модератор может добавлять участников';
  end if;
  select p.id into target_user_id
  from public.profiles p where p.username = clean_username;
  if target_user_id is null then raise exception 'Пользователь с таким username не найден'; end if;
  insert into public.community_members(community_id, user_id, role)
  values (p_community_id, target_user_id, 'member')
  on conflict (community_id, user_id) do nothing;
  return target_user_id::text;
end;
$$;
revoke all on function private.add_community_member_by_username(uuid,text) from public, anon;
grant execute on function private.add_community_member_by_username(uuid,text) to authenticated;

create or replace function public.add_community_member_by_username(
  p_community_id uuid,
  p_username text
)
returns text
language sql
security invoker
set search_path = ''
as $$
  select private.add_community_member_by_username(p_community_id, p_username);
$$;
revoke all on function public.add_community_member_by_username(uuid,text) from public, anon;
grant execute on function public.add_community_member_by_username(uuid,text) to authenticated;
