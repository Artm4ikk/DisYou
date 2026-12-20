alter table public.profiles
  add column if not exists pronouns text not null default '',
  add column if not exists profile_primary_color text not null default '#171126';
grant update (pronouns, profile_primary_color) on public.profiles to authenticated;