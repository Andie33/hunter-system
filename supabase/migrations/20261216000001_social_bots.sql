-- M6: social layer + 4 simulated bot players.
--
-- Social: friends (request/accept, bots auto-accept), party (3-5) with party streak, witnessed
-- vows, weekly auto-matched rival, duels (3/7 days), feed of real wins + reactions, notifications.
-- Everything other players see goes through SECURITY DEFINER functions that return safe columns
-- only for friends / party members. Journal and Deen never appear anywhere here.
--
-- Bots: profiles with is_bot = true, labelled BOT in the UI. They have auth.users rows with no
-- password and no identities (and are banned), so nobody can sign in as them. An hourly pg_cron
-- job (private.simulate_bots) acts for them through the same public functions players use.
-- Remove everything with admin/remove_bots.sql.

-- ---------------------------------------------------------------- settings
alter table public.user_settings add column comparison_alerts boolean not null default true;
grant insert (comparison_alerts) on public.user_settings to authenticated;
grant update (comparison_alerts) on public.user_settings to authenticated;

-- ---------------------------------------------------------------- tables
create table public.friendships (
  id           bigint generated always as identity primary key,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending','accepted')),
  created_at   timestamptz not null default now(),
  check (requester_id <> addressee_id)
);
create unique index friendships_pair on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));

create table public.parties (
  id         bigint generated always as identity primary key,
  name       text not null check (char_length(name) between 2 and 30),
  created_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.party_members (
  party_id  bigint not null references public.parties(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (party_id, user_id)
);
create unique index party_one_per_user on public.party_members (user_id);

create table public.vows (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  party_id   bigint references public.parties(id) on delete set null,
  text       text not null check (char_length(text) between 3 and 100),
  days       integer not null check (days between 3 and 30),
  start_day  date not null,
  status     text not null default 'active' check (status in ('active','kept','broken')),
  ended_at   timestamptz
);
create table public.vow_checkins (
  vow_id bigint not null references public.vows(id) on delete cascade,
  day    date not null,
  primary key (vow_id, day)
);

create table public.rivals (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  week_start date not null,
  rival_id   uuid not null references public.profiles(id) on delete cascade,
  primary key (user_id, week_start)
);

create table public.duels (
  id            bigint generated always as identity primary key,
  challenger_id uuid not null references public.profiles(id) on delete cascade,
  opponent_id   uuid not null references public.profiles(id) on delete cascade,
  days          integer not null check (days in (3, 7)),
  status        text not null default 'pending' check (status in ('pending','active','done','declined')),
  starts_at     timestamptz,
  ends_at       timestamptz,
  winner_id     uuid references public.profiles(id) on delete set null,
  challenger_xp integer,
  opponent_xp   integer,
  created_at    timestamptz not null default now()
);

create table public.feed_events (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null,   -- overall_rank | stat_rank | hunter_level | title | pr | boss | dungeon | streak | vow_kept | vow_broken | duel_won
  payload    jsonb not null default '{}'::jsonb,   -- never journal or Deen content
  created_at timestamptz not null default now()
);
create index feed_events_user_time on public.feed_events (user_id, created_at desc);

create table public.reactions (
  event_id   bigint not null references public.feed_events(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null check (kind in ('fire','strong','clap','salute')),
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

create table public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null,
  title      text not null,
  body       text not null default '',
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index notifications_user on public.notifications (user_id, created_at desc);

create table public.bot_profiles (
  user_id     uuid primary key references public.profiles(id) on delete cascade,
  personality text not null check (personality in ('gym','study','flaky','rival')),
  mode        text not null default 'on' check (mode in ('on','off')),
  mode_until  date
);

-- Server-only tables: clients read through the functions below (notifications: own rows).
do $$
declare t text;
begin
  foreach t in array array['friendships','parties','party_members','vows','vow_checkins','rivals','duels',
                           'feed_events','reactions','bot_profiles'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
alter table public.notifications enable row level security;
create policy "own rows" on public.notifications for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;

-- ---------------------------------------------------------------- helpers
create function private.week_start(p_day date default null)
returns date language sql stable set search_path = '' as $$
  select (date_trunc('week', coalesce(p_day, public.pkt_today())::timestamp))::date
$$;

create function private.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select a = b or exists (select 1 from public.friendships
    where status = 'accepted' and least(requester_id, addressee_id) = least(a, b)
      and greatest(requester_id, addressee_id) = greatest(a, b))
$$;

create function private.friend_ids(p_user uuid)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select case when requester_id = p_user then addressee_id else requester_id end
  from public.friendships where status = 'accepted' and p_user in (requester_id, addressee_id)
$$;

create function private.xp_between(p_user uuid, p_from timestamptz, p_to timestamptz)
returns integer language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0)::int from public.xp_logs
  where user_id = p_user and created_at >= p_from and created_at < p_to
$$;

create function private.week_xp(p_user uuid)
returns integer language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0)::int from public.xp_logs
  where user_id = p_user and day >= private.week_start()
$$;

create function private.notify(p_user uuid, p_kind text, p_title text, p_body text default '')
returns void language plpgsql security definer set search_path = '' as $$
begin
  if (select is_bot from public.profiles where id = p_user) then return; end if;
  insert into public.notifications (user_id, kind, title, body) values (p_user, p_kind, left(p_title, 120), left(p_body, 300));
end $$;

-- Safe public card for another player (only what friends/ladders may see).
create function private.player_card(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', p.id, 'username', p.username, 'name', p.display_name, 'is_bot', p.is_bot,
    'level', p.hunter_level, 'rank', p.overall_rank, 'total_xp', p.total_xp,
    'class', (select name from public.classes where code = p.class_code),
    'title', (select name from public.titles where code = p.equipped_title),
    'avatar', coalesce((select config from public.avatars where user_id = p.id), '{}'::jsonb),
    'inactive_days', greatest(0, extract(day from now() - p.last_active_at)::int),
    'area', case when p.age_range = '13-17' then null else (select name from public.areas where id = p.area_id) end)
  from public.profiles p where p.id = p_user
$$;

-- ---------------------------------------------------------------- feed hooks
create or replace function private.after_award(p_user uuid, p_stat text, p_amount integer, p_source text, p_events jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare e jsonb;
begin
  update public.profiles set last_active_at = now() where id = p_user;
  for e in select * from jsonb_array_elements(coalesce(p_events, '[]'::jsonb)) loop
    if e->>'type' in ('overall_rank','stat_rank')
       or (e->>'type' = 'hunter_level' and (e->>'to')::int % 5 = 0) then
      insert into public.feed_events (user_id, kind, payload) values (p_user, e->>'type', e);
    end if;
  end loop;
  return private.check_titles(p_user);
end $$;

create function private.feed_on_title() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.feed_events (user_id, kind, payload)
  values (new.user_id, 'title', jsonb_build_object('name', (select name from public.titles where code = new.title_code)));
  return new;
end $$;
create trigger feed_title after insert on public.user_titles for each row execute function private.feed_on_title();

create function private.feed_on_pr() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.is_pr and not exists (select 1 from public.feed_events where user_id = new.user_id and kind = 'pr'
                                 and payload->>'workout' = new.workout_id::text and payload->>'code' = new.exercise_code) then
    insert into public.feed_events (user_id, kind, payload)
    values (new.user_id, 'pr', jsonb_build_object('workout', new.workout_id::text, 'code', new.exercise_code,
            'exercise', (select name from public.exercises where code = new.exercise_code), 'e1rm', new.e1rm));
  end if;
  return new;
end $$;
create trigger feed_pr after insert on public.workout_sets for each row execute function private.feed_on_pr();

create function private.feed_on_task() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.is_boss and new.status = 'done' and old.status <> 'done' then
    insert into public.feed_events (user_id, kind, payload)
    values (new.user_id, 'boss', jsonb_build_object('hp', new.boss_max_hp));   -- task title stays private
  end if;
  return new;
end $$;
create trigger feed_task after update of status on public.tasks for each row execute function private.feed_on_task();

create function private.feed_on_dungeon() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'cleared' and old.status <> 'cleared' then
    insert into public.feed_events (user_id, kind, payload)
    values (new.user_id, 'dungeon', jsonb_build_object('name', (select name from public.dungeons where code = new.dungeon_code)));
  end if;
  return new;
end $$;
create trigger feed_dungeon after update of status on public.dungeon_runs for each row execute function private.feed_on_dungeon();

create function private.feed_on_streak() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.current > old.current and new.current in (7, 14, 21, 30, 50, 75, 100, 150, 200, 365) then
    insert into public.feed_events (user_id, kind, payload) values (new.user_id, 'streak', jsonb_build_object('days', new.current));
  end if;
  return new;
end $$;
create trigger feed_streak after update of current on public.user_streaks for each row execute function private.feed_on_streak();

-- ---------------------------------------------------------------- friends
create function public.search_players(p_query text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  return coalesce((select jsonb_agg(private.player_card(p.id) || jsonb_build_object(
      'friend_status', (select case when f.status = 'accepted' then 'friends'
                                    when f.requester_id = v_uid then 'sent' else 'received' end
                        from public.friendships f
                        where least(f.requester_id, f.addressee_id) = least(v_uid, p.id)
                          and greatest(f.requester_id, f.addressee_id) = greatest(v_uid, p.id))))
    from (select id from public.profiles
          where id <> v_uid and username is not null and awakened_at is not null
            and (coalesce(trim(p_query), '') = '' or username ilike '%' || trim(p_query) || '%'
                 or display_name ilike '%' || trim(p_query) || '%')
          order by is_bot desc, hunter_level desc limit 20) p), '[]'::jsonb);
end $$;

create function public.send_friend_request(p_user uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_bot boolean;
  v_f public.friendships;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_user = v_uid then raise exception 'that is you'; end if;
  select is_bot into v_bot from public.profiles where id = p_user and awakened_at is not null;
  if not found then raise exception 'player not found'; end if;
  select * into v_f from public.friendships
   where least(requester_id, addressee_id) = least(v_uid, p_user) and greatest(requester_id, addressee_id) = greatest(v_uid, p_user);
  if found then
    if v_f.status = 'pending' and v_f.addressee_id = v_uid then
      update public.friendships set status = 'accepted' where id = v_f.id;   -- they asked first
      return 'accepted';
    end if;
    return v_f.status;
  end if;
  insert into public.friendships (requester_id, addressee_id, status)
  values (v_uid, p_user, case when v_bot then 'accepted' else 'pending' end);
  if not v_bot then
    perform private.notify(p_user, 'friend', 'New friend request',
                           (select coalesce(display_name, username) from public.profiles where id = v_uid) || ' wants to be friends.');
  end if;
  return case when v_bot then 'accepted' else 'pending' end;
end $$;

create function public.respond_friend_request(p_user uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if p_accept then
    update public.friendships set status = 'accepted'
     where requester_id = p_user and addressee_id = v_uid and status = 'pending';
  else
    delete from public.friendships where requester_id = p_user and addressee_id = v_uid and status = 'pending';
  end if;
end $$;

create function public.remove_friend(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  delete from public.friendships
   where least(requester_id, addressee_id) = least(v_uid, p_user) and greatest(requester_id, addressee_id) = greatest(v_uid, p_user);
end $$;

-- Weekly friends board: friends + me, with this week's XP and today's quest ring.
create function public.friends_board()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  return jsonb_build_object(
    'board', coalesce((select jsonb_agg(x order by (x->>'week_xp')::int desc) from (
        select private.player_card(u) || jsonb_build_object(
          'me', u = v_uid,
          'week_xp', private.week_xp(u),
          'streak', coalesce((select current from public.user_streaks where user_id = u), 0),
          'quests_done', (select count(*) from public.daily_quests where user_id = u and day = public.pkt_today() and status = 'done'),
          'quests_total', greatest(3, (select count(*) from public.daily_quests where user_id = u and day = public.pkt_today()))) x
        from (select v_uid as u union select private.friend_ids(v_uid)) ids) b), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(private.player_card(requester_id))
                          from public.friendships where addressee_id = v_uid and status = 'pending'), '[]'::jsonb),
    'week_start', private.week_start());
end $$;

-- Stat-card compare with a friend (public stats only; no body metrics).
create function public.compare_with(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if not private.are_friends(v_uid, p_user) then raise exception 'friends only'; end if;
  return jsonb_build_object('me', private.player_card(v_uid), 'them', private.player_card(p_user),
    'stats', (select jsonb_agg(jsonb_build_object('code', sd.code, 'name', sd.name,
        'me', (select level from public.user_stats where user_id = v_uid and stat_code = sd.code),
        'them', (select level from public.user_stats where user_id = p_user and stat_code = sd.code),
        'me_rank', (select rank from public.user_stats where user_id = v_uid and stat_code = sd.code),
        'them_rank', (select rank from public.user_stats where user_id = p_user and stat_code = sd.code)) order by sd.sort_order)
      from public.stat_defs sd where sd.is_public),
    'week', jsonb_build_object('me', private.week_xp(v_uid), 'them', private.week_xp(p_user)));
end $$;

-- ---------------------------------------------------------------- party + vows
create function public.create_party(p_name text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_id bigint;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if exists (select 1 from public.party_members where user_id = v_uid) then raise exception 'leave your party first'; end if;
  insert into public.parties (name, created_by) values (trim(p_name), v_uid) returning id into v_id;
  insert into public.party_members (party_id, user_id) values (v_id, v_uid);
  return v_id;
end $$;

create function public.add_party_member(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_party bigint;
begin
  select party_id into v_party from public.party_members where user_id = v_uid;
  if v_party is null then raise exception 'create a party first'; end if;
  if not private.are_friends(v_uid, p_user) then raise exception 'you can only add friends'; end if;
  if (select count(*) from public.party_members where party_id = v_party) >= 5 then raise exception 'parties have up to 5 members'; end if;
  if exists (select 1 from public.party_members where user_id = p_user) then raise exception 'they are already in a party'; end if;
  insert into public.party_members (party_id, user_id) values (v_party, p_user);
  perform private.notify(p_user, 'party', 'You joined a party', (select name from public.parties where id = v_party));
end $$;

create function public.leave_party()
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_party bigint;
begin
  delete from public.party_members where user_id = v_uid returning party_id into v_party;
  if v_party is not null and not exists (select 1 from public.party_members where party_id = v_party and
       user_id in (select id from public.profiles where not is_bot)) then
    delete from public.parties where id = v_party;   -- no humans left
  end if;
end $$;

-- Vows: lazily kept/broken. A missed check-in day breaks it and the party is told.
create function private.tick_vows(p_party bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v record; m uuid; v_today date := public.pkt_today();
begin
  for v in select * from public.vows where party_id = p_party and status = 'active' loop
    if exists (select 1 from generate_series(v.start_day, least(v_today - 1, v.start_day + v.days - 1), '1 day') d
               where not exists (select 1 from public.vow_checkins c where c.vow_id = v.id and c.day = d::date)) then
      update public.vows set status = 'broken', ended_at = now() where id = v.id;
      insert into public.feed_events (user_id, kind, payload) values (v.user_id, 'vow_broken', jsonb_build_object('text', v.text));
      for m in select user_id from public.party_members where party_id = p_party and user_id <> v.user_id loop
        perform private.notify(m, 'vow', 'A vow was broken',
          (select coalesce(display_name, username) from public.profiles where id = v.user_id) || ' broke their vow: ' || v.text);
      end loop;
    elsif (select count(*) from public.vow_checkins where vow_id = v.id) >= v.days then
      update public.vows set status = 'kept', ended_at = now() where id = v.id;
      insert into public.feed_events (user_id, kind, payload) values (v.user_id, 'vow_kept', jsonb_build_object('text', v.text, 'days', v.days));
    end if;
  end loop;
end $$;

create function public.make_vow(p_text text, p_days integer)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_party bigint; m uuid;
begin
  select party_id into v_party from public.party_members where user_id = v_uid;
  if v_party is null then raise exception 'vows are witnessed by a party: join one first'; end if;
  if (select count(*) from public.vows where user_id = v_uid and status = 'active') >= 3 then raise exception 'max 3 active vows'; end if;
  insert into public.vows (user_id, party_id, text, days, start_day) values (v_uid, v_party, trim(p_text), p_days, public.pkt_today());
  for m in select user_id from public.party_members where party_id = v_party and user_id <> v_uid loop
    perform private.notify(m, 'vow', 'New vow to witness',
      (select coalesce(display_name, username) from public.profiles where id = v_uid) || ': ' || trim(p_text));
  end loop;
end $$;

create function public.checkin_vow(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_v public.vows;
begin
  select * into v_v from public.vows where id = p_id and user_id = auth.uid() and status = 'active';
  if not found then raise exception 'vow not active'; end if;
  insert into public.vow_checkins (vow_id, day) values (p_id, public.pkt_today()) on conflict do nothing;
  perform private.tick_vows(v_v.party_id);
end $$;

-- Honest break: no penalty beyond the party knowing.
create function public.break_vow(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_v public.vows; m uuid;
begin
  update public.vows set status = 'broken', ended_at = now() where id = p_id and user_id = auth.uid() and status = 'active'
  returning * into v_v;
  if not found then return; end if;
  insert into public.feed_events (user_id, kind, payload) values (v_v.user_id, 'vow_broken', jsonb_build_object('text', v_v.text));
  for m in select user_id from public.party_members where party_id = v_v.party_id and user_id <> v_v.user_id loop
    perform private.notify(m, 'vow', 'A vow was broken',
      (select coalesce(display_name, username) from public.profiles where id = v_v.user_id) || ' admitted breaking: ' || v_v.text);
  end loop;
end $$;

create function public.my_party()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_party bigint;
  v_streak integer := 0;
  d date;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select party_id into v_party from public.party_members where user_id = v_uid;
  if v_party is null then return null; end if;
  perform private.tick_vows(v_party);
  -- party streak: consecutive past days on which every member cleared (rest/busy/shield count)
  d := public.pkt_today() - 1;
  while v_streak < 365 and not exists (
      select 1 from public.party_members pm where pm.party_id = v_party
        and pm.joined_at::date <= d
        and not exists (select 1 from public.day_results r where r.user_id = pm.user_id and r.day = d
                          and r.result in ('cleared','rest','busy','shielded')))
    and exists (select 1 from public.party_members pm where pm.party_id = v_party and pm.joined_at::date <= d) loop
    v_streak := v_streak + 1;
    d := d - 1;
  end loop;
  return jsonb_build_object(
    'id', v_party, 'name', (select name from public.parties where id = v_party), 'streak', v_streak,
    'members', (select jsonb_agg(private.player_card(pm.user_id) || jsonb_build_object(
        'cleared_today', (select count(*) from public.daily_quests q where q.user_id = pm.user_id and q.day = public.pkt_today() and q.status = 'done') >= 3,
        'quests_done', (select count(*) from public.daily_quests q where q.user_id = pm.user_id and q.day = public.pkt_today() and q.status = 'done')))
      from public.party_members pm where pm.party_id = v_party),
    'vows', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'text', v.text, 'days', v.days, 'status', v.status,
        'mine', v.user_id = v_uid, 'owner', (select coalesce(display_name, username) from public.profiles where id = v.user_id),
        'done', (select count(*) from public.vow_checkins c where c.vow_id = v.id),
        'checked_today', exists (select 1 from public.vow_checkins c where c.vow_id = v.id and c.day = public.pkt_today()))
        order by v.status = 'active' desc, v.id desc)
      from public.vows v where v.party_id = v_party and (v.status = 'active' or v.ended_at > now() - interval '7 days')), '[]'::jsonb));
end $$;

-- ---------------------------------------------------------------- rival + duels
-- Weekly rival: the friend (or any player if no friends) with the closest total XP.
create function public.my_rival()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_week date := private.week_start();
  v_rival uuid;
  v_mine bigint;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select rival_id into v_rival from public.rivals where user_id = v_uid and week_start = v_week;
  if v_rival is null then
    select total_xp into v_mine from public.profiles where id = v_uid;
    select p.id into v_rival from public.profiles p
    where p.id <> v_uid and p.awakened_at is not null and p.username is not null
    order by (p.id in (select private.friend_ids(v_uid))) desc,
             (exists (select 1 from public.bot_profiles b where b.user_id = p.id and b.personality = 'rival')) desc,
             abs(p.total_xp - v_mine)
    limit 1;
    if v_rival is null then return null; end if;
    insert into public.rivals (user_id, week_start, rival_id) values (v_uid, v_week, v_rival) on conflict do nothing;
  end if;
  return jsonb_build_object('rival', private.player_card(v_rival), 'my_week', private.week_xp(v_uid),
                            'their_week', private.week_xp(v_rival), 'week_start', v_week);
end $$;

create function private.tick_duels(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare d public.duels; v_c integer; v_o integer; v_w uuid;
begin
  for d in select * from public.duels where status = 'active' and ends_at <= now()
             and p_user in (challenger_id, opponent_id) for update loop
    v_c := private.xp_between(d.challenger_id, d.starts_at, d.ends_at);
    v_o := private.xp_between(d.opponent_id, d.starts_at, d.ends_at);
    v_w := case when v_c > v_o then d.challenger_id when v_o > v_c then d.opponent_id end;
    update public.duels set status = 'done', winner_id = v_w, challenger_xp = v_c, opponent_xp = v_o where id = d.id;
    if v_w is not null then
      insert into public.feed_events (user_id, kind, payload)
      values (v_w, 'duel_won', jsonb_build_object('days', d.days, 'xp', greatest(v_c, v_o)));
      perform private.grant_chest(v_w, 'common', 'duel', d.id::text);
    end if;
    perform private.notify(d.challenger_id, 'duel', 'Duel finished',
      case when v_w = d.challenger_id then 'You won! ' when v_w is null then 'A draw. ' else 'You lost this one. ' end
      || format('%s vs %s XP', v_c, v_o));
    perform private.notify(d.opponent_id, 'duel', 'Duel finished',
      case when v_w = d.opponent_id then 'You won! ' when v_w is null then 'A draw. ' else 'You lost this one. ' end
      || format('%s vs %s XP', v_o, v_c));
  end loop;
end $$;

create function public.challenge_duel(p_user uuid, p_days integer)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_bot boolean;
begin
  if not private.are_friends(v_uid, p_user) or p_user = v_uid then raise exception 'duel a friend'; end if;
  if exists (select 1 from public.duels where status in ('pending','active')
               and least(challenger_id, opponent_id) = least(v_uid, p_user)
               and greatest(challenger_id, opponent_id) = greatest(v_uid, p_user)) then
    raise exception 'you already have a duel with them';
  end if;
  select is_bot into v_bot from public.profiles where id = p_user;
  insert into public.duels (challenger_id, opponent_id, days, status, starts_at, ends_at)
  values (v_uid, p_user, p_days, case when v_bot then 'active' else 'pending' end,
          case when v_bot then now() end, case when v_bot then now() + make_interval(days => p_days) end);
  if not v_bot then
    perform private.notify(p_user, 'duel', 'Duel challenge',
      (select coalesce(display_name, username) from public.profiles where id = v_uid) || format(' challenged you to a %s-day duel.', p_days));
  end if;
end $$;

create function public.respond_duel(p_id bigint, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.duels
     set status = case when p_accept then 'active' else 'declined' end,
         starts_at = case when p_accept then now() end,
         ends_at = case when p_accept then now() + make_interval(days => days) end
   where id = p_id and opponent_id = auth.uid() and status = 'pending';
end $$;

create function public.my_duels()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.tick_duels(v_uid);
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', d.id, 'days', d.days, 'status', d.status, 'ends_at', d.ends_at, 'incoming', d.opponent_id = v_uid,
      'opponent', private.player_card(case when d.challenger_id = v_uid then d.opponent_id else d.challenger_id end),
      'my_xp', case when d.status = 'done' then case when d.challenger_id = v_uid then d.challenger_xp else d.opponent_xp end
                    when d.status = 'active' then private.xp_between(v_uid, d.starts_at, d.ends_at) end,
      'their_xp', case when d.status = 'done' then case when d.challenger_id = v_uid then d.opponent_xp else d.challenger_xp end
                       when d.status = 'active' then private.xp_between(case when d.challenger_id = v_uid then d.opponent_id else d.challenger_id end, d.starts_at, d.ends_at) end,
      'won', d.winner_id = v_uid, 'draw', d.status = 'done' and d.winner_id is null)
      order by d.status = 'done', d.id desc)
    from public.duels d
    where v_uid in (d.challenger_id, d.opponent_id)
      and (d.status in ('pending','active') or d.ends_at > now() - interval '7 days')), '[]'::jsonb);
end $$;

-- ---------------------------------------------------------------- feed
create function public.my_feed()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', e.id, 'kind', e.kind, 'payload', e.payload, 'at', e.created_at, 'mine', e.user_id = v_uid,
      'player', private.player_card(e.user_id),
      'reactions', coalesce((select jsonb_object_agg(kind, n) from (select kind, count(*) n from public.reactions r
                             where r.event_id = e.id group by kind) x), '{}'::jsonb),
      'my_reaction', (select kind from public.reactions r where r.event_id = e.id and r.user_id = v_uid))
      order by e.created_at desc)
    from (select * from public.feed_events
          where (user_id = v_uid or user_id in (select private.friend_ids(v_uid)))
            and created_at > now() - interval '7 days'
          order by created_at desc limit 40) e), '[]'::jsonb);
end $$;

create function public.react(p_event bigint, p_kind text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_owner uuid;
begin
  select user_id into v_owner from public.feed_events where id = p_event;
  if v_owner is null or not private.are_friends(v_uid, v_owner) then raise exception 'not visible'; end if;
  if p_kind is null then
    delete from public.reactions where event_id = p_event and user_id = v_uid;
  else
    insert into public.reactions (event_id, user_id, kind) values (p_event, v_uid, p_kind)
    on conflict (event_id, user_id) do update set kind = excluded.kind, created_at = now();
  end if;
end $$;

create function public.mark_notifications_read()
returns void language sql security definer set search_path = '' as $$
  update public.notifications set read_at = now() where user_id = auth.uid() and read_at is null
$$;

-- ---------------------------------------------------------------- bots
create function private.bot_as(p_bot uuid)
returns void language sql set search_path = '' as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', p_bot, 'role', 'authenticated')::text, true)
$$;

create function private.bot_workout(p_bot uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_prog text;
  v_day integer;
  v_sets jsonb := '[]'::jsonb;
  pe record;
  v_w numeric;
  i integer;
begin
  select program_code, next_day_index into v_prog, v_day from public.user_programs where user_id = p_bot;
  if v_prog is null then return; end if;
  for pe in select x.*, e.is_bodyweight, e.std_ratio from public.program_exercises x
            join public.exercises e on e.code = x.exercise_code
            where x.program_code = v_prog and x.day_index = v_day order by x.sort_order loop
    select max(weight_kg) into v_w from public.workout_sets
     where user_id = p_bot and exercise_code = pe.exercise_code
       and workout_id = (select max(workout_id) from public.workout_sets where user_id = p_bot and exercise_code = pe.exercise_code);
    v_w := case when pe.is_bodyweight then 0
                when v_w is null then round(pe.std_ratio * 75 * 0.55 / 2.5) * 2.5
                when random() < 0.3 then v_w + 2.5 else v_w end;
    for i in 1..pe.sets loop
      v_sets := v_sets || jsonb_build_object('exercise', pe.exercise_code, 'weight', v_w,
        'reps', case when pe.is_bodyweight then least(pe.reps_high + 5, pe.reps_low + floor(random() * 8)::int)
                     else pe.reps_low + floor(random() * (pe.reps_high - pe.reps_low + 1))::int end);
    end loop;
  end loop;
  if jsonb_array_length(v_sets) > 0 then
    perform public.log_workout(v_sets, 40 + floor(random() * 30)::int, v_prog, v_day, null);
  end if;
end $$;

create function private.bot_focus(p_bot uuid, p_min integer)
returns void language plpgsql security definer set search_path = '' as $$
declare v_id bigint;
begin
  if exists (select 1 from public.focus_sessions where user_id = p_bot and status = 'active') then return; end if;
  insert into public.focus_sessions (user_id, day, planned_min, started_at, label)
  values (p_bot, public.pkt_today(), p_min, now() - make_interval(mins => p_min), 'Study')
  returning id into v_id;
  perform public.finish_focus(v_id);
end $$;

create function private.bot_quests(p_bot uuid, p_count integer)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  for q in select id from public.daily_quests
           where user_id = p_bot and day = public.pkt_today() and status = 'open' and verification = 'self'
           order by random() limit p_count loop
    perform public.complete_quest(q.id);
  end loop;
end $$;

create function private.bot_tick(p_bot uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_b public.bot_profiles;
  v_hour integer := extract(hour from now() at time zone 'Asia/Karachi');
  v_today date := public.pkt_today();
  v_dow integer := extract(isodow from v_today);
  v_target bigint;
  v_mine bigint;
  v_owner uuid;
  v_before integer;
  v_p numeric := 0.25;
  e record;
begin
  select * into v_b from public.bot_profiles where user_id = p_bot;
  perform private.bot_as(p_bot);
  perform public.my_today();                  -- evaluates past days, generates today's quests
  if v_hour < 6 or v_hour > 23 then return; end if;

  if v_b.personality = 'flaky' then
    if v_b.mode_until is null or v_b.mode_until < v_today then
      update public.bot_profiles
         set mode = case when v_b.mode = 'on' then 'off' else 'on' end,
             mode_until = v_today + case when v_b.mode = 'on' then 1 + floor(random() * 3)::int else 2 + floor(random() * 3)::int end
       where user_id = p_bot returning * into v_b;
    end if;
    if v_b.mode = 'off' then return; end if;
    v_p := 0.4;
  end if;

  if v_b.personality = 'gym' then
    if v_hour between 17 and 21 and v_dow <> 5
       and not exists (select 1 from public.workouts where user_id = p_bot and day = v_today) and random() < 0.45 then
      perform private.bot_workout(p_bot);
    end if;
  elsif v_b.personality = 'study' then
    if v_hour in (9, 10, 11, 15, 16, 20, 21, 22) and random() < 0.5 then
      perform private.bot_focus(p_bot, case when random() < 0.5 then 25 else 50 end);
    end if;
    if v_hour = 21 and random() < 0.8 then perform public.log_reading(10 + floor(random() * 20)::int, null); end if;
  elsif v_b.personality = 'flaky' then
    if random() < 0.3 then perform private.bot_focus(p_bot, 15); end if;
  elsif v_b.personality = 'rival' then
    -- rubber band: stay within a few % of the strongest real player
    select id, total_xp into v_owner, v_target from public.profiles
     where not is_bot and awakened_at is not null order by total_xp desc limit 1;
    select total_xp into v_mine from public.profiles where id = p_bot;
    if v_target is null or v_mine > v_target * 1.04 then return; end if;
    v_before := private.week_xp(p_bot);
    v_p := case when v_mine < v_target * 0.9 then 0.9 else 0.4 end;
    if v_mine < v_target * 0.97 then
      if v_hour between 18 and 21 and not exists (select 1 from public.workouts where user_id = p_bot and day = v_today) then
        perform private.bot_workout(p_bot);
      end if;
      if random() < 0.5 then perform private.bot_focus(p_bot, 25); end if;
      perform private.bot_quests(p_bot, case when v_mine < v_target * 0.9 then 3 else 1 end);
    end if;
    -- near-miss alert when the rival overtakes you this week
    if v_owner is not null and v_before <= private.week_xp(v_owner) and private.week_xp(p_bot) > private.week_xp(v_owner)
       and coalesce((select comparison_alerts from public.user_settings where user_id = v_owner), true) then
      perform private.notify(v_owner, 'rival', (select display_name from public.profiles where id = p_bot) || ' just passed you',
        format('This week: %s XP vs your %s XP. One quest closes the gap.', private.week_xp(p_bot), private.week_xp(v_owner)));
    end if;
  end if;

  if random() < v_p then perform private.bot_quests(p_bot, 1); end if;

  -- cheer friends' recent wins
  for e in select fe.id from public.feed_events fe
           where fe.created_at > now() - interval '3 hours' and fe.user_id <> p_bot
             and fe.user_id in (select private.friend_ids(p_bot))
             and not exists (select 1 from public.reactions r where r.event_id = fe.id and r.user_id = p_bot) loop
    if random() < 0.5 then
      insert into public.reactions (event_id, user_id, kind)
      values (e.id, p_bot, (array['fire','strong','clap','salute'])[1 + floor(random() * 4)::int]) on conflict do nothing;
    end if;
  end loop;
end $$;

create function private.simulate_bots()
returns void language plpgsql security definer set search_path = '' as $$
declare b record;
begin
  for b in select user_id from public.bot_profiles loop
    begin
      perform private.bot_tick(b.user_id);
    exception when others then
      raise warning 'bot % tick failed: %', b.user_id, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ---------------------------------------------------------------- create the 4 bots
do $$
declare
  v_bots jsonb := '[
    {"id":"b0700000-0000-4000-8000-000000000001","username":"iron_hamza","name":"Hamza R.","gender":"male","age":"25-34","area":"F-10","p":"gym",
     "answers":{"pushups":3,"workouts":3,"cardio":2,"reading":1,"study":1,"sleep":2,"screen":1,"wake":2,"journal":0,"social":2,"money":1,"create":0},
     "goal":"Get strong and stay consistent","program":"ppl","streak":12,
     "avatar":{"skin":"skin_3","hair":"hair_buzz","hair_color":"hc_black","beard":"beard_full","outfit":"out_tank","outfit_color":"oc_black","headwear":"hw_none","background":"bg_city"},
     "boost":{"STR":4200,"VIT":1600,"DIS":1100,"AGI":600}},
    {"id":"b0700000-0000-4000-8000-000000000002","username":"ayesha_reads","name":"Ayesha K.","gender":"female","age":"18-24","area":"G-9","p":"study",
     "answers":{"pushups":0,"workouts":1,"cardio":1,"reading":3,"study":3,"sleep":2,"screen":2,"wake":2,"journal":3,"social":1,"money":1,"create":2},
     "goal":"Top my semester","program":null,"streak":20,
     "avatar":{"skin":"skin_2","hair":"hair_long","hair_color":"hc_brown","beard":"beard_none","outfit":"out_abaya","outfit_color":"oc_teal","headwear":"hw_hijab","background":"bg_hills"},
     "boost":{"INT":4000,"WIS":2200,"DIS":1300,"CRF":700}},
    {"id":"b0700000-0000-4000-8000-000000000003","username":"bilal_onoff","name":"Bilal","gender":"male","age":"18-24","area":"I-8","p":"flaky",
     "answers":{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":0,"screen":0,"wake":0,"journal":0,"social":2,"money":0,"create":2},
     "goal":"Stop wasting time on my phone","program":null,"streak":2,
     "avatar":{"skin":"skin_4","hair":"hair_curly","hair_color":"hc_black","beard":"beard_stubble","outfit":"out_hoodie","outfit_color":"oc_olive","headwear":"hw_cap","background":"bg_night"},
     "boost":{"CHA":900,"CRF":800,"AGI":400}},
    {"id":"b0700000-0000-4000-8000-000000000004","username":"zara_rival","name":"Zara M.","gender":"female","age":"25-34","area":"H-12","p":"rival",
     "answers":{"pushups":2,"workouts":2,"cardio":2,"reading":2,"study":2,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1},
     "goal":"Beat my own records","program":"full_body","streak":5,
     "avatar":{"skin":"skin_1","hair":"hair_bun","hair_color":"hc_auburn","beard":"beard_none","outfit":"out_track","outfit_color":"oc_maroon","headwear":"hw_none","background":"bg_night"},
     "boost":{}}
  ]';
  b jsonb;
  v_id uuid;
  v_owner_xp bigint;
  s record;
  v_city smallint;
begin
  select id into v_city from public.cities limit 1;
  for b in select * from jsonb_array_elements(v_bots) loop
    v_id := (b->>'id')::uuid;
    if exists (select 1 from public.profiles where id = v_id) then continue; end if;
    insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data, raw_user_meta_data,
                            banned_until, created_at, updated_at, is_sso_user)
    values (v_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            (b->>'username') || '@bots.invalid', '{"provider":"bot","providers":[]}',
            jsonb_build_object('full_name', b->>'name'), 'infinity', now(), now(), false);
    update public.profiles
       set is_bot = true, username = b->>'username', display_name = b->>'name', gender = b->>'gender',
           age_range = b->>'age', city_id = v_city,
           area_id = (select id from public.areas where name = b->>'area')
     where id = v_id;
    perform private.bot_as(v_id);
    perform public.complete_awakening(b->'answers', b->>'goal', false);
    perform public.my_today();
    if b->>'program' is not null then perform public.choose_program(b->>'program'); end if;
    insert into public.avatars (user_id, config) values (v_id, b->'avatar');
    insert into public.bot_profiles (user_id, personality) values (v_id, b->>'p');
    -- an established history so the boards look alive
    for s in select key, value::int as v from jsonb_each_text(b->'boost') loop
      perform private.award_xp(v_id, s.key, s.v, 'bot_seed', null, 'Starting history', false, false);
    end loop;
    if b->>'p' = 'rival' then
      select max(total_xp) into v_owner_xp from public.profiles where not is_bot and awakened_at is not null;
      v_owner_xp := (coalesce(v_owner_xp, 0) - (select total_xp from public.profiles where id = v_id)) / 6;
      if v_owner_xp > 0 then
        for s in select code as key, 0 as v from (values ('STR'), ('INT'), ('DIS'), ('AGI'), ('VIT'), ('CHA')) x(code) loop
          perform private.award_xp(v_id, s.key, v_owner_xp::int, 'bot_seed', null, 'Starting history', false, false);
        end loop;
      end if;
    end if;
    update public.user_streaks set current = (b->>'streak')::int, best = greatest(best, (b->>'streak')::int) where user_id = v_id;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  -- seeding is not news
  delete from public.feed_events where user_id in (select user_id from public.bot_profiles);
end $$;

-- ---------------------------------------------------------------- schedule
create extension if not exists pg_cron;
select cron.schedule('hunter-bots-hourly', '7 * * * *', 'select private.simulate_bots()');

-- ---------------------------------------------------------------- grants
revoke execute on all functions in schema private from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'search_players(text)', 'send_friend_request(uuid)', 'respond_friend_request(uuid, boolean)', 'remove_friend(uuid)',
    'friends_board()', 'compare_with(uuid)', 'create_party(text)', 'add_party_member(uuid)', 'leave_party()',
    'make_vow(text, integer)', 'checkin_vow(bigint)', 'break_vow(bigint)', 'my_party()', 'my_rival()',
    'challenge_duel(uuid, integer)', 'respond_duel(bigint, boolean)', 'my_duels()', 'my_feed()',
    'react(bigint, text)', 'mark_notifications_read()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
