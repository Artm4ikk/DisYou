-- Community invite codes: only owners/moderators create them; any authenticated user can redeem a valid code once.
create table if not exists public.community_invites (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  token text not null unique default replace(gen_random_uuid()::text, '-', ''),
  created_by uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null default (now() + interval '7 days'),
  max_uses integer not null default 100 check (max_uses > 0),
  uses_count integer not null default 0 check (uses_count >= 0),
  created_at timestamptz not null default now()
);
alter table public.community_invites enable row level security;
revoke all on public.community_invites from public, anon, authenticated;

create or replace function private.create_community_invite(p_community_id uuid)
returns text language plpgsql security definer set search_path = ''
as $$
declare actor_role text; invite_token text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select m.role into actor_role from public.community_members m
  where m.community_id = p_community_id and m.user_id = auth.uid();
  if actor_role is null or actor_role not in ('owner', 'moderator') then
    raise exception 'Только владелец или модератор может создавать приглашения';
  end if;
  insert into public.community_invites(community_id, created_by)
  values (p_community_id, auth.uid()) returning token into invite_token;
  return invite_token;
end;
$$;
revoke all on function private.create_community_invite(uuid) from public, anon;
grant execute on function private.create_community_invite(uuid) to authenticated;
create or replace function public.create_community_invite(p_community_id uuid)
returns text language sql security invoker set search_path = ''
as $$ select private.create_community_invite(p_community_id); $$;
revoke all on function public.create_community_invite(uuid) from public, anon;
grant execute on function public.create_community_invite(uuid) to authenticated;

create or replace function private.join_community_by_invite(p_token text)
returns text language plpgsql security definer set search_path = ''
as $$
declare invite_row public.community_invites%rowtype; inserted_count integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into invite_row from public.community_invites i
  where i.token = lower(trim(coalesce(p_token, ''))) for update;
  if not found then raise exception 'Приглашение не найдено'; end if;
  if invite_row.expires_at <= now() then raise exception 'Срок действия приглашения истёк'; end if;
  if invite_row.uses_count >= invite_row.max_uses then raise exception 'Лимит использований приглашения исчерпан'; end if;
  insert into public.community_members(community_id, user_id, role)
  values (invite_row.community_id, auth.uid(), 'member')
  on conflict (community_id, user_id) do nothing;
  get diagnostics inserted_count = row_count;
  if inserted_count > 0 then
    update public.community_invites set uses_count = uses_count + 1 where id = invite_row.id;
  end if;
  return invite_row.community_id::text;
end;
$$;
revoke all on function private.join_community_by_invite(text) from public, anon;
grant execute on function private.join_community_by_invite(text) to authenticated;
create or replace function public.join_community_by_invite(p_token text)
returns text language sql security invoker set search_path = ''
as $$ select private.join_community_by_invite(p_token); $$;
revoke all on function public.join_community_by_invite(text) from public, anon;
grant execute on function public.join_community_by_invite(text) to authenticated;

drop policy if exists "No direct access to community invites" on public.community_invites;
create policy "No direct access to community invites"
on public.community_invites for all to authenticated
using (false) with check (false);
