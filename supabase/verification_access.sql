-- DiscYou verification access and secure HOST decisions.
-- Applied to the Supabase project upeyieiseuzmzpghhlmr.

begin;

alter table public.verification_requests
  alter column user_id set not null,
  alter column username set not null,
  alter column reason set not null,
  alter column status set not null;

alter table public.verification_requests
  add constraint verification_requests_user_id_fkey
    foreign key (user_id) references auth.users(id) on delete cascade,
  add constraint verification_requests_status_check
    check (status in ('pending','approved','rejected')),
  add constraint verification_requests_reason_length_check
    check (char_length(btrim(reason)) between 1 and 1000);

create unique index if not exists verification_requests_one_pending_per_user
  on public.verification_requests(user_id)
  where status = 'pending';

alter table public.verification_requests enable row level security;

drop policy if exists verification_requests_read_own_or_host on public.verification_requests;
create policy verification_requests_read_own_or_host
  on public.verification_requests for select to authenticated
  using (
    user_id = (select auth.uid())
    or coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') in ('host','admin')
  );

drop policy if exists verification_requests_insert_own_pending on public.verification_requests;
create policy verification_requests_insert_own_pending
  on public.verification_requests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'pending'
    and char_length(btrim(reason)) between 1 and 1000
  );

drop policy if exists verification_requests_update_host_only on public.verification_requests;
create policy verification_requests_update_host_only
  on public.verification_requests for update to authenticated
  using (coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') in ('host','admin'))
  with check (coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') in ('host','admin'));

revoke all on table public.verification_requests from public, anon;
grant select, insert, update on table public.verification_requests to authenticated;

drop policy if exists profiles_host_update on public.profiles;
create policy profiles_host_update
  on public.profiles for update to authenticated
  using (coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') in ('host','admin'))
  with check (coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') in ('host','admin'));

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create or replace function private.guard_verified_badge()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.is_verified is distinct from old.is_verified
     and coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') not in ('host','admin')
     and coalesce((select auth.jwt() ->> 'role'), '') <> 'service_role'
  then
    raise exception 'Only DiscYou HOST can change verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_verified_badge on public.profiles;
create trigger guard_verified_badge
  before update of is_verified on public.profiles
  for each row execute function private.guard_verified_badge();

create or replace function public.decide_verification_request(
  p_request_id bigint,
  p_approve boolean
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if coalesce((select auth.jwt() -> 'app_metadata' ->> 'role'), '') not in ('host','admin') then
    raise exception 'Only DiscYou HOST can decide verification requests'
      using errcode = '42501';
  end if;

  update public.verification_requests
     set status = case when p_approve then 'approved' else 'rejected' end
   where id = p_request_id and status = 'pending'
   returning user_id into v_user_id;

  if v_user_id is null then
    raise exception 'Pending verification request not found';
  end if;

  update public.profiles
     set is_verified = p_approve
   where id = v_user_id;

  if not found then
    raise exception 'Profile not found for verification request';
  end if;
end;
$$;

revoke all on function public.decide_verification_request(bigint, boolean) from public, anon;
grant execute on function public.decide_verification_request(bigint, boolean) to authenticated;

-- One-time role assignment for the existing official DiscYou account.
update auth.users u
set raw_app_meta_data = coalesce(u.raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('role','host')
where u.id = (
  select p.id from public.profiles p where p.username = 'discyou_official'
);

commit;
