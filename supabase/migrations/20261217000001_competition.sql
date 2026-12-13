-- M7: competition.
--
-- Leagues: weekly groups of up to 50 inside a tier (Bronze..Sovereign); top 20% go up, bottom 20%
--   go down; 6-week seasons with a one-tier soft reset. Closed lazily and by a weekly cron job.
-- Ladders: area + city, weekly (weighted by stat_defs.ladder_weight) and all-time, snapshotted into
--   ladder_entries (every 10 min, or on read when stale). prev_place = place at the start of the PKT
--   day, which gives rank arrows and "who passed you". Under-18s are never on area/city ladders.
-- Area wars: monthly, sector vs sector by total weighted XP of adult members; winners get a title.
-- Co-focus raids: a party focus session; anyone leaving (tab hidden / app closed) loses the loot
--   for everyone. Finishing requires every human member to have pinged near the end.
-- Comparison: percentiles among people like you, you vs past you, social proof, area MVP,
--   captain and #1 per stat. Every value is computed here; clients only read results.

-- ---------------------------------------------------------------- helpers
create function private.points_between(p_user uuid, p_from date, p_to date)
returns integer language sql stable security definer set search_path = '' as $$
  select coalesce(round(sum(x.amount * coalesce(sd.ladder_weight, 1))), 0)::int
  from public.xp_logs x left join public.stat_defs sd on sd.code = x.stat_code
  where x.user_id = p_user and x.day between p_from and p_to
$$;

create function private.ladder_area(p_user uuid)
returns smallint language sql stable security definer set search_path = '' as $$
  select coalesce(a.merged_into_area_id, a.id) from public.profiles p join public.areas a on a.id = p.area_id
  where p.id = p_user
$$;

create function private.is_minor(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select age_range = '13-17' from public.profiles where id = p_user), false)
$$;

-- ---------------------------------------------------------------- seasons + leagues
create table public.seasons (
  id        smallint generated always as identity primary key,
  name      text not null,
  starts_on date not null unique,
  ends_on   date not null
);

create table public.league_members (
  week_start   date not null,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  season_id    smallint not null references public.seasons(id),
  tier         smallint not null check (tier between 1 and 6),
  group_no     integer not null,
  final_points integer,
  final_place  integer,
  group_size   integer,
  result       text check (result in ('up','down','stay')),
  primary key (week_start, user_id)
);
create index league_members_group on public.league_members (week_start, tier, group_no);

create function private.tier_name(p_tier integer)
returns text language sql immutable set search_path = '' as $$
  select (array['Bronze','Silver','Gold','Platinum','Diamond','Sovereign'])[p_tier]
$$;

-- Current season (creates the next 6-week season when the last one has ended).
create function private.current_season()
returns public.seasons language plpgsql security definer set search_path = '' as $$
declare v_s public.seasons; v_ws date := private.week_start();
begin
  select * into v_s from public.seasons where v_ws between starts_on and ends_on;
  if found then return v_s; end if;
  insert into public.seasons (name, starts_on, ends_on)
  values ('Season ' || ((select count(*) from public.seasons) + 1), v_ws, v_ws + 41)
  returning * into v_s;
  return v_s;
end $$;

-- Closes every finished league week: places, promotion / demotion, notifications.
create function private.close_league_weeks()
returns void language plpgsql security definer set search_path = '' as $$
declare r record; v_ws date := private.week_start();
begin
  if not exists (select 1 from public.league_members where week_start < v_ws and result is null) then return; end if;
  update public.league_members m set final_points = private.points_between(m.user_id, m.week_start, m.week_start + 6)
   where m.week_start < v_ws and m.result is null;
  with ranked as (
    select week_start, user_id, tier,
           row_number() over (partition by week_start, tier, group_no order by final_points desc, user_id) as place,
           count(*) over (partition by week_start, tier, group_no) as n,
           final_points
    from public.league_members where week_start < v_ws and result is null)
  update public.league_members m
     set final_place = r.place, group_size = r.n,
         result = case
           when r.n >= 3 and r.tier < 6 and r.final_points > 0 and r.place <= greatest(1, r.n / 5) then 'up'
           when r.n >= 3 and r.tier > 1 and r.place > r.n - greatest(1, r.n / 5) then 'down'
           else 'stay' end
    from ranked r
   where m.week_start = r.week_start and m.user_id = r.user_id;
  for r in select * from public.league_members where week_start = v_ws - 7 and result is not null
             and not exists (select 1 from public.notifications n where n.user_id = league_members.user_id
                               and n.kind = 'league' and n.created_at > now() - interval '6 days') loop
    perform private.notify(r.user_id, 'league',
      case r.result when 'up' then 'Promoted to ' || private.tier_name(r.tier + 1) || '!'
                    when 'down' then 'Dropped to ' || private.tier_name(r.tier - 1)
                    else 'League week closed' end,
      format('You finished #%s of %s with %s XP.', r.final_place, r.group_size, r.final_points));
    if r.result = 'up' then
      insert into public.feed_events (user_id, kind, payload)
      values (r.user_id, 'league_up', jsonb_build_object('tier', private.tier_name(r.tier + 1)));
    end if;
  end loop;
end $$;

-- Puts a player into this week's league group (lazily).
create function private.ensure_league(p_user uuid)
returns public.league_members language plpgsql security definer set search_path = '' as $$
declare
  v_ws date := private.week_start();
  v_m public.league_members;
  v_last public.league_members;
  v_season public.seasons := private.current_season();
  v_tier integer;
  v_group integer;
begin
  select * into v_m from public.league_members where week_start = v_ws and user_id = p_user;
  if found then return v_m; end if;
  select * into v_last from public.league_members where user_id = p_user and week_start < v_ws order by week_start desc limit 1;
  if v_last.user_id is not null then
    v_tier := v_last.tier + case v_last.result when 'up' then 1 when 'down' then -1 else 0 end;
    if v_last.season_id <> v_season.id then v_tier := v_tier - 1; end if;   -- new season: soft reset
  else
    v_tier := case (select overall_rank from public.profiles where id = p_user)
                when 'S' then 6 when 'A' then 5 when 'B' then 4 when 'C' then 3 when 'D' then 2 else 1 end;
  end if;
  v_tier := least(6, greatest(1, v_tier));
  select group_no into v_group from public.league_members where week_start = v_ws and tier = v_tier
   group by group_no having count(*) < 50 order by group_no limit 1;
  if v_group is null then
    v_group := coalesce((select max(group_no) from public.league_members where week_start = v_ws and tier = v_tier), 0) + 1;
  end if;
  insert into public.league_members (week_start, user_id, season_id, tier, group_no)
  values (v_ws, p_user, v_season.id, v_tier, v_group) returning * into v_m;
  return v_m;
end $$;

create function public.my_league()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_m public.league_members;
  v_s public.seasons;
  v_ws date := private.week_start();
  v_rows jsonb;
  v_n integer;
  v_zone integer;
  v_last public.league_members;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.close_league_weeks();
  v_m := private.ensure_league(v_uid);
  select * into v_s from public.seasons where id = v_m.season_id;
  select count(*) into v_n from public.league_members where week_start = v_ws and tier = v_m.tier and group_no = v_m.group_no;
  v_zone := case when v_n >= 3 then greatest(1, v_n / 5) else 0 end;
  select jsonb_agg(x order by (x->>'place')::int) into v_rows from (
    select private.player_card(m.user_id) || jsonb_build_object(
             'points', m.pts, 'me', m.user_id = v_uid, 'place', row_number() over (order by m.pts desc, m.user_id),
             'zone', case when row_number() over (order by m.pts desc, m.user_id) <= v_zone and v_m.tier < 6 and m.pts > 0 then 'up'
                          when row_number() over (order by m.pts desc, m.user_id) > v_n - v_zone and v_m.tier > 1 then 'down' end) x
    from (select user_id, private.points_between(user_id, v_ws, v_ws + 6) pts from public.league_members
          where week_start = v_ws and tier = v_m.tier and group_no = v_m.group_no) m) t;
  select * into v_last from public.league_members where user_id = v_uid and week_start = v_ws - 7;
  return jsonb_build_object(
    'tier', v_m.tier, 'tier_name', private.tier_name(v_m.tier), 'group', v_m.group_no,
    'season', v_s.name, 'season_week', (v_ws - v_s.starts_on) / 7 + 1, 'season_weeks', (v_s.ends_on - v_s.starts_on + 1) / 7,
    'week_ends', v_ws + 7, 'zone_size', v_zone, 'members', coalesce(v_rows, '[]'::jsonb),
    'last_week', case when v_last.user_id is null then null else jsonb_build_object(
        'result', v_last.result, 'place', v_last.final_place, 'size', v_last.group_size,
        'points', v_last.final_points, 'tier_name', private.tier_name(v_last.tier)) end);
end $$;

-- ---------------------------------------------------------------- ladders
create table public.ladder_entries (
  scope        text not null check (scope in ('area','city')),
  scope_id     smallint not null,
  period       text not null check (period in ('week','all')),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  points       bigint not null,
  place        integer not null,
  prev_place   integer,
  prev_day     date not null,
  refreshed_at timestamptz not null default now(),
  primary key (scope, scope_id, period, user_id)
);

create function private.refresh_ladders()
returns void language plpgsql security definer set search_path = '' as $$
declare v_today date := public.pkt_today(); v_ws date := private.week_start();
begin
  with eligible as (
    select p.id, p.city_id, coalesce(a.merged_into_area_id, a.id) as area_id, p.total_xp,
           private.points_between(p.id, v_ws, v_ws + 6) as week_pts
    from public.profiles p join public.areas a on a.id = p.area_id
    where p.awakened_at is not null and p.username is not null and p.age_range <> '13-17' and p.city_id is not null),
  rows as (
    select 'area' scope, area_id scope_id, 'week' period, id, week_pts::bigint pts from eligible
    union all select 'area', area_id, 'all', id, total_xp from eligible
    union all select 'city', city_id, 'week', id, week_pts from eligible
    union all select 'city', city_id, 'all', id, total_xp from eligible)
  insert into public.ladder_entries (scope, scope_id, period, user_id, points, place, prev_place, prev_day, refreshed_at)
  select scope, scope_id, period, id, pts, rank() over (partition by scope, scope_id, period order by pts desc)::int,
         null, v_today, now()
  from rows
  on conflict (scope, scope_id, period, user_id) do update
    set points = excluded.points, place = excluded.place, refreshed_at = now(),
        prev_place = case when public.ladder_entries.prev_day < v_today then public.ladder_entries.place
                          else public.ladder_entries.prev_place end,
        prev_day = v_today;
  -- players who left a ladder (moved area, turned out to be a minor, ...) were not refreshed above
  delete from public.ladder_entries where refreshed_at < now();
end $$;

-- Ladder view for me: top 10, around me (+-5), my place, percentile, arrow, who passed me, next target.
create function public.my_ladder(p_scope text, p_period text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_id smallint;
  v_me public.ladder_entries;
  v_n integer;
  v_above public.ladder_entries;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_scope not in ('area','city') or p_period not in ('week','all') then raise exception 'bad ladder'; end if;
  if private.is_minor(v_uid) then
    return jsonb_build_object('hidden', true, 'reason', 'Area and city ladders are for 18+. Your friends, party and league boards still count.');
  end if;
  if coalesce((select max(refreshed_at) from public.ladder_entries), 'epoch') < now() - interval '1 minute' then
    perform private.refresh_ladders();
  end if;
  v_id := case p_scope when 'area' then private.ladder_area(v_uid) else (select city_id from public.profiles where id = v_uid) end;
  if v_id is null then return jsonb_build_object('hidden', true, 'reason', 'Set your area in your profile to join the ladders.'); end if;
  select * into v_me from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period and user_id = v_uid;
  select count(*) into v_n from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period;
  select * into v_above from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period
     and points > v_me.points order by points asc limit 1;
  return jsonb_build_object(
    'scope_name', case p_scope when 'area' then (select name from public.areas where id = v_id) else (select name from public.cities where id = v_id) end,
    'count', v_n, 'place', v_me.place, 'points', v_me.points,
    'arrow', case when v_me.prev_place is null then 0 else v_me.prev_place - v_me.place end,
    'top_percent', case when v_n > 0 and v_me.place is not null then greatest(1, ceil(100.0 * v_me.place / v_n))::int end,
    'next', case when v_above.user_id is null then null else jsonb_build_object(
        'name', (select coalesce(display_name, username) from public.profiles where id = v_above.user_id),
        'gap', v_above.points - v_me.points + 1) end,
    'passed_me', coalesce((select jsonb_agg(coalesce(p.display_name, p.username)) from public.ladder_entries e
        join public.profiles p on p.id = e.user_id
        where e.scope = p_scope and e.scope_id = v_id and e.period = p_period and e.user_id <> v_uid
          and v_me.prev_place is not null and e.prev_place > v_me.prev_place and e.place < v_me.place), '[]'::jsonb),
    'rows', coalesce((select jsonb_agg(private.player_card(e.user_id) || jsonb_build_object(
          'place', e.place, 'points', e.points, 'me', e.user_id = v_uid,
          'arrow', case when e.prev_place is null then 0 else e.prev_place - e.place end) order by e.place, e.user_id)
        from public.ladder_entries e
        where e.scope = p_scope and e.scope_id = v_id and e.period = p_period
          and (e.place <= 10 or e.place between coalesce(v_me.place, 0) - 5 and coalesce(v_me.place, 0) + 5)), '[]'::jsonb));
end $$;

-- ---------------------------------------------------------------- area wars
create table public.area_wars (
  id             bigint generated always as identity primary key,
  city_id        smallint not null references public.cities(id),
  month          date not null,
  status         text not null default 'active' check (status in ('active','done')),
  winner_area_id smallint references public.areas(id),
  unique (city_id, month)
);
create table public.area_war_results (
  war_id  bigint not null references public.area_wars(id) on delete cascade,
  area_id smallint not null references public.areas(id),
  points  bigint not null,
  members integer not null,
  place   integer not null,
  primary key (war_id, area_id)
);

-- Standings for one city and month: adult members, current (merged) area, weighted XP.
create function private.war_standings(p_city smallint, p_month date)
returns table (area_id smallint, points bigint, members integer, place integer)
language sql stable security definer set search_path = '' as $$
  with m as (
    select coalesce(a.merged_into_area_id, a.id) as area_id,
           private.points_between(p.id, p_month, (p_month + interval '1 month')::date - 1) as pts
    from public.profiles p join public.areas a on a.id = p.area_id
    where p.city_id = p_city and p.awakened_at is not null and p.age_range <> '13-17')
  select area_id, sum(pts)::bigint, count(*)::int, rank() over (order by sum(pts) desc)::int
  from m group by area_id
$$;

create function private.close_area_wars()
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_month date := date_trunc('month', public.pkt_today())::date;
  w public.area_wars;
  u uuid;
begin
  for w in select * from public.area_wars where status = 'active' and month < v_month for update loop
    insert into public.area_war_results (war_id, area_id, points, members, place)
    select w.id, s.area_id, s.points, s.members, s.place from private.war_standings(w.city_id, w.month) s
    on conflict do nothing;
    update public.area_wars set status = 'done',
           winner_area_id = (select area_id from public.area_war_results where war_id = w.id and points > 0 order by place, area_id limit 1)
     where id = w.id returning * into w;
    if w.winner_area_id is not null then
      for u in select p.id from public.profiles p join public.areas a on a.id = p.area_id
               where coalesce(a.merged_into_area_id, a.id) = w.winner_area_id and p.age_range <> '13-17'
                 and private.points_between(p.id, w.month, (w.month + interval '1 month')::date - 1) > 0 loop
        insert into public.user_titles (user_id, title_code) values (u, 'area_champion') on conflict do nothing;
        perform private.notify(u, 'war', 'Your area won the war!',
          (select name from public.areas where id = w.winner_area_id) || ' took ' || to_char(w.month, 'FMMonth') || '. Area Champion title unlocked.');
      end loop;
    end if;
  end loop;
end $$;

create function public.area_war()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_city smallint;
  v_area smallint;
  v_month date := date_trunc('month', public.pkt_today())::date;
  v_mine integer;
  v_last public.area_wars;
  v_ws date := private.week_start();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.close_area_wars();
  select city_id into v_city from public.profiles where id = v_uid;
  if v_city is null then return null; end if;
  insert into public.area_wars (city_id, month) values (v_city, v_month) on conflict do nothing;
  v_area := case when private.is_minor(v_uid) then null else private.ladder_area(v_uid) end;
  v_mine := private.points_between(v_uid, v_month, (v_month + interval '1 month')::date - 1);
  select * into v_last from public.area_wars where city_id = v_city and status = 'done' order by month desc limit 1;
  return jsonb_build_object(
    'month', v_month, 'days_left', ((v_month + interval '1 month')::date - public.pkt_today()),
    'my_area', (select name from public.areas where id = v_area), 'my_points', v_mine,
    'standings', coalesce((select jsonb_agg(jsonb_build_object('area', a.name, 'points', s.points, 'members', s.members,
                              'place', s.place, 'mine', s.area_id = v_area) order by s.place, a.name)
                          from private.war_standings(v_city, v_month) s join public.areas a on a.id = s.area_id), '[]'::jsonb),
    'last_winner', (select name from public.areas where id = v_last.winner_area_id),
    'last_month', v_last.month,
    -- area roles (adults only): weekly MVP (last week), captain (top all-time, active this week), #1 per stat
    'mvp', (select private.player_card(p.id) || jsonb_build_object('points', private.points_between(p.id, v_ws - 7, v_ws - 1))
            from public.profiles p join public.areas a on a.id = p.area_id
            where v_area is not null and coalesce(a.merged_into_area_id, a.id) = v_area and p.age_range <> '13-17' and p.awakened_at is not null
            order by private.points_between(p.id, v_ws - 7, v_ws - 1) desc limit 1),
    'captain', (select private.player_card(p.id)
                from public.profiles p join public.areas a on a.id = p.area_id
                where v_area is not null and coalesce(a.merged_into_area_id, a.id) = v_area and p.age_range <> '13-17'
                  and p.awakened_at is not null and p.last_active_at > now() - interval '7 days'
                order by p.total_xp desc limit 1),
    'stat_kings', coalesce((select jsonb_agg(k order by k->>'stat') from (
        select distinct on (us.stat_code) jsonb_build_object('stat', us.stat_code, 'level', us.level,
               'name', coalesce(p.display_name, p.username), 'is_bot', p.is_bot, 'me', p.id = v_uid) k
        from public.user_stats us join public.profiles p on p.id = us.user_id join public.areas a on a.id = p.area_id
        join public.stat_defs sd on sd.code = us.stat_code and sd.is_public
        where v_area is not null and coalesce(a.merged_into_area_id, a.id) = v_area and p.age_range <> '13-17' and p.awakened_at is not null
        order by us.stat_code, us.xp desc) x), '[]'::jsonb));
end $$;

-- ---------------------------------------------------------------- comparison bundle
create function public.my_comparison()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_p public.profiles;
  v_today date := public.pkt_today();
  v_ws date := private.week_start();
  v_week integer;
  v_peers integer;
  v_below integer;
  v_area smallint;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select * into v_p from public.profiles where id = v_uid;
  v_week := private.points_between(v_uid, v_ws, v_ws + 6);
  v_area := private.ladder_area(v_uid);
  -- people like you: same area, age range and rank (aggregate only)
  select count(*), count(*) filter (where private.points_between(p.id, v_ws, v_ws + 6) < v_week)
    into v_peers, v_below
  from public.profiles p join public.areas a on a.id = p.area_id
  where p.id <> v_uid and p.awakened_at is not null and coalesce(a.merged_into_area_id, a.id) = v_area
    and p.age_range = v_p.age_range and p.overall_rank = v_p.overall_rank;
  return jsonb_build_object(
    'peers', v_peers,
    'peer_percent_beaten', case when v_peers > 0 then round(100.0 * v_below / v_peers)::int end,
    'peer_label', format('%s-Rank, %s, %s', v_p.overall_rank, v_p.age_range, (select name from public.areas where id = v_area)),
    'week', v_week,
    'last_week', private.points_between(v_uid, v_ws - 7, v_ws - 1),
    'last_week_same_point', private.points_between(v_uid, v_ws - 7, v_today - 7),
    'month', private.points_between(v_uid, v_today - 29, v_today),
    'prev_month', private.points_between(v_uid, v_today - 59, v_today - 30),
    'area_name', (select name from public.areas where id = v_area),
    'area_trained_today', (select count(distinct w.user_id) from public.workouts w join public.profiles p on p.id = w.user_id
                           join public.areas a on a.id = p.area_id
                           where w.day = v_today and coalesce(a.merged_into_area_id, a.id) = v_area),
    'city_focused_today', (select count(distinct f.user_id) from public.focus_sessions f join public.profiles p on p.id = f.user_id
                           where f.day = v_today and f.status = 'done' and p.city_id = v_p.city_id),
    'city_cleared_today', (select count(*) from (select q.user_id from public.daily_quests q join public.profiles p on p.id = q.user_id
                           where q.day = v_today and q.status = 'done' and p.city_id = v_p.city_id
                           group by q.user_id having count(*) >= 3) c));
end $$;

-- ---------------------------------------------------------------- co-focus raids
create table public.raids (
  id         bigint generated always as identity primary key,
  host_id    uuid not null references public.profiles(id) on delete cascade,
  minutes    integer not null check (minutes in (25, 50)),
  status     text not null default 'lobby' check (status in ('lobby','active','done','failed')),
  created_at timestamptz not null default now(),
  starts_at  timestamptz,
  ends_at    timestamptz,
  failed_by  uuid references public.profiles(id) on delete set null
);
create table public.raid_members (
  raid_id   bigint not null references public.raids(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  focus_id  bigint references public.focus_sessions(id) on delete set null,
  last_seen timestamptz not null default now(),
  primary key (raid_id, user_id)
);

create function private.my_open_raid(p_user uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select r.id from public.raids r join public.raid_members m on m.raid_id = r.id
  where m.user_id = p_user and r.status in ('lobby','active') order by r.id desc limit 1
$$;

create function private.fail_raid(p_raid bigint, p_by uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  update public.raids set status = 'failed', failed_by = p_by, ends_at = least(coalesce(ends_at, now()), now())
   where id = p_raid and status = 'active';
  if not found then return; end if;
  update public.focus_sessions set status = 'abandoned', ended_at = now()
   where id in (select focus_id from public.raid_members where raid_id = p_raid) and status = 'active';
  for m in select user_id from public.raid_members where raid_id = p_raid and user_id is distinct from p_by loop
    perform private.notify(m.user_id, 'raid', 'Raid failed',
      coalesce((select coalesce(display_name, username) from public.profiles where id = p_by), 'Someone') || ' left early. The loot is lost.');
  end loop;
end $$;

create function public.create_raid(p_minutes integer)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_id bigint;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if private.my_open_raid(v_uid) is not null then raise exception 'you are already in a raid'; end if;
  insert into public.raids (host_id, minutes) values (v_uid, p_minutes) returning id into v_id;
  insert into public.raid_members (raid_id, user_id) values (v_id, v_uid);
  return v_id;
end $$;

-- Invite a friend. Bots join on the spot (unless the flaky one is in an "off" stretch).
create function public.invite_to_raid(p_user uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_raid bigint; v_bot public.bot_profiles;
begin
  select id into v_raid from public.raids where host_id = v_uid and status = 'lobby' order by id desc limit 1;
  if v_raid is null then raise exception 'open a raid first'; end if;
  if not private.are_friends(v_uid, p_user) or p_user = v_uid then raise exception 'invite friends only'; end if;
  if (select count(*) from public.raid_members where raid_id = v_raid) >= 5 then raise exception 'raids have up to 5 hunters'; end if;
  if private.my_open_raid(p_user) is not null then return 'busy'; end if;
  select * into v_bot from public.bot_profiles where user_id = p_user;
  if found then
    if v_bot.mode = 'off' then return 'declined'; end if;
    insert into public.raid_members (raid_id, user_id) values (v_raid, p_user);
    return 'joined';
  end if;
  perform private.notify(p_user, 'raid', 'Co-focus raid invite',
    (select coalesce(display_name, username) from public.profiles where id = v_uid) || ' invited you to a focus raid. Open Focus to join.');
  insert into public.raid_members (raid_id, user_id, last_seen) values (v_raid, p_user, 'epoch');   -- 'epoch' = invited, not joined
  return 'invited';
end $$;

create function public.join_raid(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.raid_members set last_seen = now()
   where raid_id = p_id and user_id = auth.uid()
     and exists (select 1 from public.raids where id = p_id and status = 'lobby');
  if not found then raise exception 'raid not open'; end if;
end $$;

create function public.start_raid(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_r public.raids; m record; v_f bigint;
begin
  select * into v_r from public.raids where id = p_id and host_id = v_uid and status = 'lobby' for update;
  if not found then raise exception 'raid not open'; end if;
  delete from public.raid_members where raid_id = p_id and last_seen = 'epoch';   -- invited but never joined
  if (select count(*) from public.raid_members where raid_id = p_id) < 2 then raise exception 'invite at least one friend'; end if;
  update public.raids set status = 'active', starts_at = now(), ends_at = now() + make_interval(mins => minutes)
   where id = p_id returning * into v_r;
  for m in select user_id from public.raid_members where raid_id = p_id loop
    update public.focus_sessions set status = 'abandoned', ended_at = now() where user_id = m.user_id and status = 'active';
    insert into public.focus_sessions (user_id, day, planned_min, label, started_at)
    values (m.user_id, public.pkt_today(), v_r.minutes, 'Co-focus raid', v_r.starts_at) returning id into v_f;
    update public.raid_members set focus_id = v_f, last_seen = now() where raid_id = p_id and user_id = m.user_id;
  end loop;
  return public.my_raid();
end $$;

-- Heartbeat from the raid screen (every ~30 s while visible).
create function public.raid_ping(p_id bigint)
returns void language sql security definer set search_path = '' as $$
  update public.raid_members set last_seen = now() where raid_id = p_id and user_id = auth.uid()
$$;

create function public.leave_raid(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_r public.raids;
begin
  select * into v_r from public.raids where id = p_id;
  if not found or not exists (select 1 from public.raid_members where raid_id = p_id and user_id = v_uid) then return; end if;
  if v_r.status = 'lobby' then
    if v_r.host_id = v_uid then delete from public.raids where id = p_id;
    else delete from public.raid_members where raid_id = p_id and user_id = v_uid; end if;
  elsif v_r.status = 'active' then
    perform private.fail_raid(p_id, v_uid);
  end if;
end $$;

-- Finish after the timer: everyone's focus counts, plus the shared loot.
create function public.finish_raid(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_r public.raids;
  m record;
  v_award jsonb;
  v_mine jsonb;
  v_loot jsonb;
begin
  select * into v_r from public.raids where id = p_id for update;
  if not found or not exists (select 1 from public.raid_members where raid_id = p_id and user_id = v_uid) then raise exception 'not your raid'; end if;
  if v_r.status = 'done' then raise exception 'already finished'; end if;
  if v_r.status <> 'active' then raise exception 'raid failed'; end if;
  if now() < v_r.ends_at - interval '15 seconds' then raise exception 'raid not finished yet'; end if;
  -- every human must have been present near the end (closing the app = leaving)
  if exists (select 1 from public.raid_members rm join public.profiles p on p.id = rm.user_id
             where rm.raid_id = p_id and not p.is_bot and rm.last_seen < v_r.ends_at - interval '2 minutes') then
    perform private.fail_raid(p_id, (select rm.user_id from public.raid_members rm join public.profiles p on p.id = rm.user_id
                                     where rm.raid_id = p_id and not p.is_bot order by rm.last_seen limit 1));
    raise exception 'raid failed: someone left early';
  end if;
  update public.raids set status = 'done' where id = p_id;
  for m in select rm.user_id, rm.focus_id from public.raid_members rm where rm.raid_id = p_id loop
    update public.focus_sessions set status = 'done', ended_at = now() where id = m.focus_id and status = 'active';
    v_award := private.award_xp(m.user_id, 'INT', v_r.minutes * 2, 'focus', m.focus_id::text, 'Co-focus raid', true, true);
    v_loot := private.award_xp(m.user_id, 'INT', v_r.minutes, 'raid', p_id::text, 'Raid loot', false, true);
    perform private.grant_chest(m.user_id, case when v_r.minutes >= 50 then 'rare' else 'common' end, 'raid', p_id::text);
    perform private.sync_verified_quests(m.user_id);
    if m.user_id = v_uid then
      v_mine := jsonb_build_object('award', v_award || jsonb_build_object('quest_title', 'Raid cleared'), 'loot', v_loot,
                                   'chest', case when v_r.minutes >= 50 then 'rare' else 'common' end);
    end if;
  end loop;
  return v_mine;
end $$;

create function public.my_raid()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_r public.raids;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select r.* into v_r from public.raids r join public.raid_members m on m.raid_id = r.id
   where m.user_id = v_uid and (r.status in ('lobby','active') or r.ends_at > now() - interval '30 minutes')
   order by r.id desc limit 1;
  if not found then return null; end if;
  -- abandoned: nobody finished it long after the end
  if v_r.status = 'active' and now() > v_r.ends_at + interval '30 minutes' then
    perform private.fail_raid(v_r.id, null);
    select * into v_r from public.raids where id = v_r.id;
  end if;
  return jsonb_build_object(
    'id', v_r.id, 'minutes', v_r.minutes, 'status', v_r.status, 'host', v_r.host_id = v_uid,
    'starts_at', v_r.starts_at, 'ends_at', v_r.ends_at, 'server_now', now(),
    'failed_by', (select coalesce(display_name, username) from public.profiles where id = v_r.failed_by),
    'members', (select jsonb_agg(private.player_card(rm.user_id) || jsonb_build_object(
                  'joined', rm.last_seen > 'epoch', 'me', rm.user_id = v_uid) order by rm.user_id = v_r.host_id desc)
                from public.raid_members rm where rm.raid_id = v_r.id),
    'invites', case when v_r.status = 'lobby' and v_r.host_id <> v_uid
                    and (select last_seen from public.raid_members where raid_id = v_r.id and user_id = v_uid) = 'epoch'
               then true else false end);
end $$;

-- Bots in a raid don't run their own focus sessions (that would abandon the raid session).
create or replace function private.bot_focus(p_bot uuid, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare v_id bigint;
begin
  if exists (select 1 from public.focus_sessions where user_id = p_bot and status = 'active') then return; end if;
  if private.my_open_raid(p_bot) is not null then return; end if;
  insert into public.focus_sessions (user_id, day, planned_min, started_at, label)
  values (p_bot, public.pkt_today(), p_min, now() - make_interval(mins => p_min), 'Study')
  returning id into v_id;
  perform public.finish_focus(v_id);
end $$;

-- Bots join leagues too.
create or replace function private.simulate_bots()
returns void language plpgsql security definer set search_path = '' as $$
declare b record;
begin
  perform private.close_league_weeks();
  for b in select user_id from public.bot_profiles loop
    begin
      perform private.bot_tick(b.user_id);
      perform private.ensure_league(b.user_id);
    exception when others then
      raise warning 'bot % tick failed: %', b.user_id, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ---------------------------------------------------------------- lock down
do $$
declare t text;
begin
  foreach t in array array['seasons','league_members','ladder_entries','area_wars','area_war_results','raids','raid_members'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- Everyone already playing gets a league seat now.
do $$
declare p record;
begin
  for p in select id from public.profiles where awakened_at is not null loop
    perform private.ensure_league(p.id);
  end loop;
  perform private.refresh_ladders();
end $$;

-- Cron: ladders every 10 min, league close Monday 00:10 PKT, area wars daily check 00:15 PKT.
select cron.schedule('hunter-ladders', '*/10 * * * *', 'select private.refresh_ladders()');
select cron.schedule('hunter-leagues-weekly', '10 19 * * 0', 'select private.close_league_weeks()');
select cron.schedule('hunter-area-wars', '15 19 * * *', 'select private.close_area_wars()');

revoke execute on all functions in schema private from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array['my_league()','my_ladder(text, text)','area_war()','my_comparison()',
    'create_raid(integer)','invite_to_raid(uuid)','join_raid(bigint)','start_raid(bigint)','raid_ping(bigint)',
    'leave_raid(bigint)','finish_raid(bigint)','my_raid()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
