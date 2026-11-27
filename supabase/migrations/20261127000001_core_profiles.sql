-- M1: cities, areas, profiles, public_profiles view.
-- Security: profiles rows are created by a trigger on auth.users. Clients may update ONLY
-- the personal columns granted below, on their own row. Level/XP/rank columns are written
-- exclusively by server functions (later milestones).

create extension if not exists citext with schema extensions;

-- ---------- reference tables ----------
create table public.cities (
  id         smallint generated always as identity primary key,
  name       text not null unique,
  timezone   text not null default 'Asia/Karachi',
  active     boolean not null default true
);

create table public.areas (
  id                  smallint generated always as identity primary key,
  city_id             smallint not null references public.cities(id),
  name                text not null,
  sort_order          smallint not null default 0,
  active              boolean not null default true,
  merged_into_area_id smallint references public.areas(id),
  unique (city_id, name)
);

alter table public.cities enable row level security;
alter table public.areas  enable row level security;
create policy "cities readable" on public.cities for select to anon, authenticated using (true);
create policy "areas readable"  on public.areas  for select to anon, authenticated using (true);

-- ---------- profiles ----------
create table public.profiles (
  id              uuid primary key references auth.users(id) on delete cascade,
  username        extensions.citext unique
                  check (username ~ '^[a-zA-Z0-9_]{3,20}$'),
  display_name    text check (char_length(display_name) between 1 and 40),
  age_range       text check (age_range in ('13-17','18-24','25-34','35-44','45+')),
  gender          text check (gender in ('male','female','prefer_not_to_say')),
  city_id         smallint references public.cities(id),
  area_id         smallint references public.areas(id),
  main_goal       text check (char_length(main_goal) <= 200),
  -- server-controlled columns (no client UPDATE grant) --
  is_bot          boolean not null default false,
  hunter_level    integer not null default 1,
  total_xp        bigint  not null default 0,
  overall_rank    text    not null default 'E' check (overall_rank in ('E','D','C','B','A','S')),
  class_code      text,
  awakened_at     timestamptz,
  signup_number   bigint generated always as identity,
  created_at      timestamptz not null default now(),
  last_active_at  timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Owner can read their full row.
create policy "own profile readable" on public.profiles
  for select to authenticated using (id = (select auth.uid()));

-- Owner can update their own row, but only the columns granted below.
create policy "own profile updatable" on public.profiles
  for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (username, display_name, age_range, gender, city_id, area_id, main_goal)
  on public.profiles to authenticated;

-- Area must belong to the chosen city.
create function public.check_profile_area() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.area_id is not null and not exists (
    select 1 from public.areas a where a.id = new.area_id and a.city_id = new.city_id
  ) then
    raise exception 'Area does not belong to city';
  end if;
  return new;
end $$;

create trigger profiles_area_check before insert or update of area_id, city_id
  on public.profiles for each row execute function public.check_profile_area();

-- Auto-create a profile for every new auth user.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, left(coalesce(new.raw_user_meta_data->>'full_name',
                                new.raw_user_meta_data->>'name'), 40));
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

revoke execute on function public.handle_new_user()   from public, anon, authenticated;
revoke execute on function public.check_profile_area() from public, anon, authenticated;

-- ---------- public view (the ONLY way to see other players) ----------
-- Runs with the view owner's rights so it can bypass the owner-only RLS above,
-- but exposes safe columns only. Under-18 players never reveal their area.
create view public.public_profiles with (security_invoker = false) as
select p.id, p.username, p.display_name, p.is_bot, p.hunter_level, p.total_xp,
       p.overall_rank, p.class_code, p.city_id,
       case when p.age_range = '13-17' then null else p.area_id end as area_id,
       p.last_active_at
from public.profiles p
where p.username is not null;

revoke all on public.public_profiles from anon, authenticated;
grant select on public.public_profiles to authenticated;
