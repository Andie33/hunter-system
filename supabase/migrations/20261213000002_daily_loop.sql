-- M3: daily quests, streaks, shields, penalties, comeback, rest days, busy mode,
-- focus timer, reading log, wake-up check-in, quit streaks, hidden Balance stat.
--
-- Days are evaluated lazily: whenever the player opens the app (my_today), every
-- finished day since the last evaluation is scored, then today's quests are generated.
-- No cron job is needed for a single player; bots (M6) will call the same functions.

-- ---------------------------------------------------------------- settings columns
alter table public.user_settings
  add column wake_time   time not null default '06:30',
  add column focus_stats text[],
  add column busy_until  date;

-- Client may write only harmless preference columns; focus stats and busy mode go through RPCs.
revoke insert, update on public.user_settings from authenticated;
grant insert (user_id, sfx_on, haptics_on, deen_enabled, wake_time, updated_at) on public.user_settings to authenticated;
grant update (sfx_on, haptics_on, deen_enabled, wake_time, updated_at) on public.user_settings to authenticated;

-- ---------------------------------------------------------------- quest library
create table public.quest_library (
  code         text primary key,
  stat_code    text not null references public.stat_defs(code),
  kind         text not null check (kind in ('daily','starter','penalty','comeback')),
  title        text not null,
  subtitle     text not null default '',
  xp           integer not null check (xp between 10 and 300),
  verification text not null default 'self' check (verification in ('self','focus','reading','wakeup')),
  target       integer not null default 0 check (target >= 0),   -- minutes / pages
  min_rank     text not null default 'E' references public.rank_thresholds(rank),
  active       boolean not null default true
);
alter table public.quest_library enable row level security;
create policy "read" on public.quest_library for select to authenticated using (true);
revoke all on public.quest_library from anon, authenticated;
grant select on public.quest_library to authenticated;

-- ---------------------------------------------------------------- player tables
create table public.daily_quests (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  day          date not null,
  library_code text not null references public.quest_library(code),
  kind         text not null check (kind in ('daily','side','starter','penalty','comeback')),
  stat_code    text not null references public.stat_defs(code),
  title        text not null,
  subtitle     text not null,
  xp           integer not null,
  verification text not null,
  target       integer not null default 0,
  progress     integer not null default 0,
  status       text not null default 'open' check (status in ('open','done','failed')),
  completed_at timestamptz,
  created_at   timestamptz not null default now(),
  unique (user_id, day, library_code)
);
create index daily_quests_user_day on public.daily_quests (user_id, day);

create table public.user_streaks (
  user_id            uuid primary key references public.profiles(id) on delete cascade,
  current            integer not null default 0,
  best               integer not null default 0,
  shields            integer not null default 1 check (shields between 0 and 3),
  missed_in_row      integer not null default 0,  -- days with zero quests (rank on the line)
  zero_run           integer not null default 0,  -- consecutive inactive days (comeback)
  last_evaluated_day date not null,
  last_news_day      date not null
);

create table public.day_results (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  result  text not null check (result in ('cleared','partial','missed','shielded','rest','busy')),
  done    integer not null,
  quota   integer not null,
  primary key (user_id, day)
);

create table public.rest_days (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  kind    text not null check (kind in ('rest','busy')),
  primary key (user_id, day)
);

-- Recorded now, applied to ladders/leagues in M7.
create table public.rank_drops (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  day        date not null,
  created_at timestamptz not null default now()
);

create table public.focus_sessions (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  day         date not null,
  planned_min integer not null check (planned_min between 5 and 120),
  label       text check (char_length(label) <= 60),
  status      text not null default 'active' check (status in ('active','done','abandoned')),
  started_at  timestamptz not null default now(),
  ended_at    timestamptz
);
create unique index focus_one_active on public.focus_sessions (user_id) where status = 'active';

create table public.reading_logs (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  day        date not null,
  pages      integer not null check (pages between 1 and 300),
  book       text check (char_length(book) <= 100),
  created_at timestamptz not null default now()
);

create table public.wake_checkins (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  at      timestamptz not null default now(),
  primary key (user_id, day)
);

create table public.quit_habits (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  name           text not null check (char_length(name) between 1 and 60),
  started_at     timestamptz not null default now(),
  best_days      integer not null default 0,
  last_claim_day date,
  active         boolean not null default true,
  created_at     timestamptz not null default now()
);

do $$
declare t text;
begin
  foreach t in array array['daily_quests','user_streaks','day_results','rest_days','rank_drops',
                           'focus_sessions','reading_logs','wake_checkins','quit_habits'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "own rows" on public.%I for select to authenticated using (user_id = (select auth.uid()))', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------- helpers
create function private.rank_order(p_rank text)
returns smallint language sql stable set search_path = '' as $$
  select sort_order from public.rank_thresholds where rank = p_rank
$$;

create function private.ensure_player(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_top text[];
  v_focus text[];
begin
  insert into public.user_settings (user_id) values (p_user) on conflict do nothing;
  insert into public.user_streaks (user_id, last_evaluated_day, last_news_day)
  values (p_user, public.pkt_today() - 1, public.pkt_today() - 1) on conflict do nothing;

  -- Default focus stats: the two strongest stats + Discipline (or the third strongest).
  if (select focus_stats from public.user_settings where user_id = p_user) is null then
    select array_agg(code) into v_top from (
      select us.stat_code as code
      from public.user_stats us join public.stat_defs sd on sd.code = us.stat_code
      where us.user_id = p_user and sd.is_public
      order by us.xp desc, sd.sort_order limit 3) t;
    if cardinality(v_top) = 3 then
      v_focus := v_top[1:2];
      v_focus := case when 'DIS' = any (v_focus) then v_top else v_focus || 'DIS'::text end;
      update public.user_settings set focus_stats = v_focus where user_id = p_user;
    end if;
  end if;
end $$;

-- ---------------------------------------------------------------- quest progress
-- Recomputes progress for verified quests (focus / reading / wakeup) from the logs and
-- completes any that reached their target. Idempotent. Returns award results.
create function private.sync_verified_quests(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_day date := public.pkt_today();
  v_q public.daily_quests;
  v_total integer;
  v_awards jsonb := '[]'::jsonb;
begin
  for v_q in select * from public.daily_quests
             where user_id = p_user and day = v_day and status = 'open' and verification <> 'self'
             order by id for update loop
    v_total := case v_q.verification
      when 'focus' then (select coalesce(sum(planned_min), 0) from public.focus_sessions
                         where user_id = p_user and day = v_day and status = 'done')
      when 'reading' then (select coalesce(sum(pages), 0) from public.reading_logs
                           where user_id = p_user and day = v_day)
      when 'wakeup' then (select count(*) from public.wake_checkins where user_id = p_user and day = v_day)
    end;
    if v_total >= greatest(v_q.target, 1) then
      update public.daily_quests set progress = greatest(target, 1), status = 'done', completed_at = now()
       where id = v_q.id;
      v_awards := v_awards || (private.award_xp(p_user, v_q.stat_code, v_q.xp, 'quest', v_q.id::text, v_q.title, true, true)
                               || jsonb_build_object('quest_title', v_q.title));
    else
      update public.daily_quests set progress = v_total where id = v_q.id;
    end if;
  end loop;
  return v_awards;
end $$;

-- ---------------------------------------------------------------- quest generation
create function private.add_quest(p_user uuid, p_day date, p_code text, p_kind text, p_xp_factor numeric default 1)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.daily_quests (user_id, day, library_code, kind, stat_code, title, subtitle, xp,
                                   verification, target)
  select p_user, p_day, ql.code, p_kind, ql.stat_code, ql.title, ql.subtitle,
         greatest(10, round(ql.xp * p_xp_factor))::int, ql.verification, ql.target
  from public.quest_library ql where ql.code = p_code
  on conflict do nothing;
end $$;

create function private.pick_daily(p_user uuid, p_stat text, p_exclude text[], p_easiest boolean default false)
returns text language sql stable security definer set search_path = '' as $$
  select ql.code
  from public.quest_library ql
  join public.rank_thresholds rt on rt.rank = ql.min_rank
  left join public.user_stats us on us.user_id = p_user and us.stat_code = p_stat
  where ql.active and ql.kind = 'daily' and ql.stat_code = p_stat
    and rt.sort_order <= private.rank_order(coalesce(us.rank, 'E'))
    and ql.code <> all (coalesce(p_exclude, '{}'))
  order by case when p_easiest then rt.sort_order else 0 end,
           -- prefer the player's top two eligible tiers
           (rt.sort_order >= private.rank_order(coalesce(us.rank, 'E')) - 1) desc,
           random()
  limit 1
$$;

create function private.generate_day(p_user uuid, p_day date, p_after text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_focus text[];
  v_yesterday text[];
  v_used text[] := '{}';
  v_code text;
  v_s text;
  v_kind text;
begin
  select kind into v_kind from public.rest_days where user_id = p_user and day = p_day;
  if v_kind = 'rest' then return; end if;   -- rest day: no quests

  select focus_stats into v_focus from public.user_settings where user_id = p_user;
  select coalesce(array_agg(library_code), '{}') into v_yesterday
  from public.daily_quests where user_id = p_user and day = p_day - 1;

  -- 1. two-minute starter
  select code into v_code from public.quest_library
  where active and kind = 'starter' and code <> all (v_yesterday) order by random() limit 1;
  if v_code is not null then perform private.add_quest(p_user, p_day, v_code, 'starter'); end if;

  if v_kind = 'busy' then
    -- busy mode: one easy quest only
    v_code := private.pick_daily(p_user, coalesce(v_focus[1], 'DIS'), v_yesterday, true);
    if v_code is not null then perform private.add_quest(p_user, p_day, v_code, 'daily'); end if;
    return;
  end if;

  -- 2. penalty or comeback
  if p_after = 'comeback' then
    select code into v_code from public.quest_library where active and kind = 'comeback' order by random() limit 1;
    if v_code is not null then perform private.add_quest(p_user, p_day, v_code, 'comeback'); end if;
  elsif p_after = 'penalty' then
    select code into v_code from public.quest_library where active and kind = 'penalty' order by random() limit 1;
    if v_code is not null then perform private.add_quest(p_user, p_day, v_code, 'penalty'); end if;
  end if;

  -- 3. one quest per focus stat
  foreach v_s in array coalesce(v_focus, array['STR','INT','DIS']) loop
    v_code := private.pick_daily(p_user, v_s, v_yesterday || v_used);
    if v_code is not null then
      perform private.add_quest(p_user, p_day, v_code, 'daily');
      v_used := v_used || v_code;
    end if;
  end loop;

  -- 4. side quest from another stat (easiest tier, 70% XP)
  select private.pick_daily(p_user, sd.code, v_yesterday || v_used, true) into v_code
  from public.stat_defs sd
  where sd.is_public and sd.code <> all (coalesce(v_focus, '{}'))
  order by random() limit 1;
  if v_code is not null then perform private.add_quest(p_user, p_day, v_code, 'side', 0.7); end if;
end $$;

-- ---------------------------------------------------------------- day evaluation
create function private.evaluate_day(p_user uuid, p_day date)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_quota constant integer := 3;
  v_rest text;
  v_done integer;
  v_result text;
  v_st public.user_streaks;
  v_distinct integer;
begin
  select * into v_st from public.user_streaks where user_id = p_user for update;
  select kind into v_rest from public.rest_days where user_id = p_user and day = p_day;
  select count(*) filter (where status = 'done'), count(distinct stat_code) filter (where status = 'done')
    into v_done, v_distinct
  from public.daily_quests where user_id = p_user and day = p_day;

  update public.daily_quests set status = 'failed' where user_id = p_user and day = p_day and status = 'open';

  if v_rest is not null then
    v_result := v_rest;                                  -- streak frozen, nothing lost
  elsif v_done >= v_quota then
    v_result := 'cleared';
    v_st.current := v_st.current + 1;
    v_st.best := greatest(v_st.best, v_st.current);
    if v_st.current % 7 = 0 and v_st.shields < 3 then v_st.shields := v_st.shields + 1; end if;
    v_st.missed_in_row := 0;
    v_st.zero_run := 0;
  else
    if v_st.shields > 0 then
      v_result := 'shielded';                            -- shield absorbs the miss
      v_st.shields := v_st.shields - 1;
    else
      v_result := case when v_done > 0 then 'partial' else 'missed' end;
      v_st.current := 0;
      if v_done = 0 then
        v_st.missed_in_row := v_st.missed_in_row + 1;
        if v_st.missed_in_row >= 3 then                  -- rank on the line
          insert into public.rank_drops (user_id, day) values (p_user, p_day);
          v_st.missed_in_row := 0;
        end if;
      else
        v_st.missed_in_row := 0;
      end if;
    end if;
    v_st.zero_run := case when v_done = 0 then v_st.zero_run + 1 else 0 end;
  end if;

  update public.user_streaks set current = v_st.current, best = v_st.best, shields = v_st.shields,
         missed_in_row = v_st.missed_in_row, zero_run = v_st.zero_run
   where user_id = p_user;
  insert into public.day_results (user_id, day, result, done, quota)
  values (p_user, p_day, v_result, v_done, v_quota) on conflict (user_id, day) do nothing;

  -- Hidden Balance stat: unlocks when every public stat is C or higher; afterwards each
  -- cleared day across 3+ different stats feeds it.
  if not exists (select 1 from public.user_stats where user_id = p_user and stat_code = 'BAL') then
    if not exists (select 1 from public.stat_defs sd
                   left join public.user_stats us on us.user_id = p_user and us.stat_code = sd.code
                   where sd.is_public and private.rank_order(coalesce(us.rank, 'E')) < private.rank_order('C')) then
      insert into public.user_stats (user_id, stat_code) values (p_user, 'BAL');
    end if;
  elsif v_result = 'cleared' and v_distinct >= 3 then
    perform private.award_xp(p_user, 'BAL', 50, 'balance', p_day::text, 'Balanced day', false, false);
  end if;

  return v_result;
end $$;

-- Scores every finished day since the last visit, then makes sure today has quests.
create function private.ensure_day(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_today date := public.pkt_today();
  v_st public.user_streaks;
  v_d date;
  v_last text;
  v_after text := null;
begin
  perform private.ensure_player(p_user);
  select * into v_st from public.user_streaks where user_id = p_user for update;

  v_d := v_st.last_evaluated_day + 1;
  while v_d < v_today loop
    v_last := private.evaluate_day(p_user, v_d);
    v_d := v_d + 1;
  end loop;
  update public.user_streaks set last_evaluated_day = v_today - 1 where user_id = p_user;

  if not exists (select 1 from public.daily_quests where user_id = p_user and day = v_today) then
    select * into v_st from public.user_streaks where user_id = p_user;
    if v_st.zero_run >= 3 then
      v_after := 'comeback';
    elsif exists (select 1 from public.day_results
                  where user_id = p_user and day = v_today - 1 and result in ('missed','partial')) then
      v_after := 'penalty';
    end if;
    perform private.generate_day(p_user, v_today, v_after);
  end if;
end $$;

-- ---------------------------------------------------------------- public RPCs
create function public.my_today()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_now_pkt timestamp := now() at time zone 'Asia/Karachi';
  v_set public.user_settings;
  v_st public.user_streaks;
  v_news jsonb;
  v_drops integer;
  v_rest text;
  v_wake_start timestamp;
  v_wake_end timestamp;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if (select awakened_at from public.profiles where id = v_uid) is null then
    raise exception 'complete the Awakening first';
  end if;

  perform private.ensure_day(v_uid);
  perform private.sync_verified_quests(v_uid);   -- e.g. a focus session finished before quests existed

  select * into v_set from public.user_settings where user_id = v_uid;
  select * into v_st from public.user_streaks where user_id = v_uid;
  select kind into v_rest from public.rest_days where user_id = v_uid and day = v_today;

  -- News since the player last looked: day results + tier drops.
  select coalesce(jsonb_agg(jsonb_build_object('day', day, 'result', result, 'done', done, 'quota', quota)
                            order by day), '[]'::jsonb)
    into v_news
  from (select * from public.day_results where user_id = v_uid and day > v_st.last_news_day
        order by day desc limit 7) r;
  select count(*) into v_drops from public.rank_drops where user_id = v_uid and day > v_st.last_news_day;
  update public.user_streaks set last_news_day = v_today - 1 where user_id = v_uid;

  v_wake_start := v_today + v_set.wake_time - interval '60 minutes';
  v_wake_end   := v_today + v_set.wake_time + interval '30 minutes';

  return jsonb_build_object(
    'day', v_today,
    'server_now', now(),
    'mode', coalesce(v_rest, 'normal'),
    'busy_until', v_set.busy_until,
    'rest_available', not exists (select 1 from public.rest_days
                                  where user_id = v_uid and kind = 'rest'
                                    and date_trunc('week', day) = date_trunc('week', v_today::timestamp)),
    'quota', case when v_rest = 'busy' then 1 else 3 end,
    'quests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', q.id, 'kind', q.kind, 'stat', q.stat_code, 'title', q.title, 'subtitle', q.subtitle,
        'xp', q.xp, 'verification', q.verification, 'target', q.target, 'progress', q.progress,
        'status', q.status)
        order by case q.kind when 'starter' then 0 when 'penalty' then 1 when 'comeback' then 1
                             when 'daily' then 2 else 3 end, q.id)
      from public.daily_quests q where q.user_id = v_uid and q.day = v_today), '[]'::jsonb),
    'streak', jsonb_build_object('current', v_st.current, 'best', v_st.best, 'shields', v_st.shields,
                                 'missed_in_row', v_st.missed_in_row),
    'news', jsonb_build_object('days', v_news, 'rank_drops', v_drops),
    'focus', jsonb_build_object(
        'active', (select jsonb_build_object('id', f.id, 'planned_min', f.planned_min, 'label', f.label,
                                             'started_at', f.started_at)
                   from public.focus_sessions f where f.user_id = v_uid and f.status = 'active'),
        'minutes_today', (select coalesce(sum(planned_min), 0) from public.focus_sessions
                          where user_id = v_uid and day = v_today and status = 'done')),
    'reading_pages_today', (select coalesce(sum(pages), 0) from public.reading_logs
                            where user_id = v_uid and day = v_today),
    'wake', jsonb_build_object(
        'time', to_char(v_set.wake_time, 'HH24:MI'),
        'checked', exists (select 1 from public.wake_checkins where user_id = v_uid and day = v_today),
        'window_open', v_now_pkt between v_wake_start and v_wake_end,
        'window_start', to_char(v_wake_start, 'HH24:MI'),
        'window_end', to_char(v_wake_end, 'HH24:MI')),
    'habits', coalesce((select jsonb_agg(jsonb_build_object(
        'id', h.id, 'name', h.name,
        'days', ((now() at time zone 'Asia/Karachi')::date - (h.started_at at time zone 'Asia/Karachi')::date),
        'best_days', h.best_days, 'claimed_today', h.last_claim_day = v_today) order by h.id)
      from public.quit_habits h where h.user_id = v_uid and h.active), '[]'::jsonb),
    'focus_stats', to_jsonb(v_set.focus_stats),
    'balance_unlocked', exists (select 1 from public.user_stats where user_id = v_uid and stat_code = 'BAL')
  );
end $$;

-- Self-reported quests only; verified ones complete through their own actions.
create function public.complete_quest(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_q public.daily_quests;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select * into v_q from public.daily_quests where id = p_id and user_id = v_uid for update;
  if not found then raise exception 'quest not found'; end if;
  if v_q.day <> public.pkt_today() then raise exception 'quest expired'; end if;
  if v_q.status <> 'open' then raise exception 'quest already %', v_q.status; end if;
  if v_q.verification <> 'self' then raise exception 'this quest completes automatically'; end if;

  update public.daily_quests set status = 'done', progress = greatest(target, 1), completed_at = now()
   where id = p_id;
  return private.award_xp(v_uid, v_q.stat_code, v_q.xp, 'quest', p_id::text, v_q.title, true, true)
         || jsonb_build_object('quest_title', v_q.title);
end $$;

-- ---- focus timer
create function public.start_focus(p_minutes integer, p_label text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_row public.focus_sessions;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_minutes not between 5 and 120 then raise exception 'focus must be 5-120 minutes'; end if;
  -- An old session left running is abandoned automatically.
  update public.focus_sessions set status = 'abandoned', ended_at = now()
   where user_id = v_uid and status = 'active';
  insert into public.focus_sessions (user_id, day, planned_min, label)
  values (v_uid, public.pkt_today(), p_minutes, nullif(trim(p_label), ''))
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'planned_min', v_row.planned_min, 'label', v_row.label,
                            'started_at', v_row.started_at, 'server_now', now());
end $$;

create function public.finish_focus(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_f public.focus_sessions;
  v_award jsonb;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select * into v_f from public.focus_sessions where id = p_id and user_id = v_uid for update;
  if not found or v_f.status <> 'active' then raise exception 'no active session'; end if;
  -- The server clock decides: you cannot finish early.
  if now() < v_f.started_at + make_interval(mins => v_f.planned_min) - interval '15 seconds' then
    raise exception 'session not finished yet';
  end if;
  update public.focus_sessions set status = 'done', ended_at = now() where id = p_id;
  v_award := private.award_xp(v_uid, 'INT', v_f.planned_min * 2, 'focus', p_id::text,
                              'Focus session', true, true) || jsonb_build_object('quest_title', 'Focus session complete');
  return jsonb_build_object('award', v_award, 'quests', private.sync_verified_quests(v_uid));
end $$;

create function public.abandon_focus(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.focus_sessions set status = 'abandoned', ended_at = now()
   where id = p_id and user_id = auth.uid() and status = 'active';
end $$;

-- ---- reading log
create function public.log_reading(p_pages integer, p_book text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_before integer;
  v_xp_pages integer;
  v_award jsonb := null;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_pages not between 1 and 300 then raise exception 'pages must be 1-300'; end if;
  select coalesce(sum(pages), 0) into v_before from public.reading_logs where user_id = v_uid and day = v_today;
  insert into public.reading_logs (user_id, day, pages, book) values (v_uid, v_today, p_pages, nullif(trim(p_book), ''));
  -- XP for the first 60 pages a day (3 XP per page).
  v_xp_pages := greatest(0, least(p_pages, 60 - v_before));
  if v_xp_pages > 0 then
    v_award := private.award_xp(v_uid, 'INT', v_xp_pages * 3, 'reading', null,
                                format('Read %s pages', p_pages), true, true)
               || jsonb_build_object('quest_title', format('Read %s pages', p_pages));
  end if;
  return jsonb_build_object('award', v_award, 'quests', private.sync_verified_quests(v_uid));
end $$;

-- ---- wake-up check-in
create function public.check_in_wake()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_now timestamp := now() at time zone 'Asia/Karachi';
  v_wake time;
  v_award jsonb;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.ensure_player(v_uid);
  select wake_time into v_wake from public.user_settings where user_id = v_uid;
  if v_now not between v_today + v_wake - interval '60 minutes' and v_today + v_wake + interval '30 minutes' then
    raise exception 'outside your wake-up window';
  end if;
  insert into public.wake_checkins (user_id, day) values (v_uid, v_today) on conflict do nothing;
  if not found then raise exception 'already checked in today'; end if;
  v_award := private.award_xp(v_uid, 'DIS', 60, 'wakeup', v_today::text, 'Wake-up check-in', true, true)
             || jsonb_build_object('quest_title', 'Woke up on time');
  return jsonb_build_object('award', v_award, 'quests', private.sync_verified_quests(v_uid));
end $$;

-- ---- quit streaks
create function public.add_quit_habit(p_name text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_id bigint;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if (select count(*) from public.quit_habits where user_id = auth.uid() and active) >= 5 then
    raise exception 'at most 5 habits';
  end if;
  insert into public.quit_habits (user_id, name) values (auth.uid(), trim(p_name)) returning id into v_id;
  return v_id;
end $$;

create function public.claim_quit_day(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_h public.quit_habits;
  v_days integer;
begin
  select * into v_h from public.quit_habits where id = p_id and user_id = v_uid and active for update;
  if not found then raise exception 'habit not found'; end if;
  if v_h.last_claim_day = public.pkt_today() then raise exception 'already claimed today'; end if;
  v_days := public.pkt_today() - (v_h.started_at at time zone 'Asia/Karachi')::date;
  update public.quit_habits set last_claim_day = public.pkt_today(), best_days = greatest(best_days, v_days)
   where id = p_id;
  return private.award_xp(v_uid, 'DIS', 20, 'quit_streak', p_id::text, 'Still clean: ' || v_h.name, true, true)
         || jsonb_build_object('quest_title', format('%s: day %s', v_h.name, v_days));
end $$;

create function public.reset_quit_habit(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.quit_habits
     set best_days = greatest(best_days, public.pkt_today() - (started_at at time zone 'Asia/Karachi')::date),
         started_at = now(), last_claim_day = null
   where id = p_id and user_id = auth.uid() and active;
end $$;

create function public.archive_quit_habit(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.quit_habits set active = false where id = p_id and user_id = auth.uid();
end $$;

-- ---- rest day, busy mode, focus stats
create function public.take_rest_day()
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_today date := public.pkt_today();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if exists (select 1 from public.rest_days where user_id = v_uid and kind = 'rest'
             and date_trunc('week', day) = date_trunc('week', v_today::timestamp)) then
    raise exception 'one rest day per week';
  end if;
  if exists (select 1 from public.rest_days where user_id = v_uid and day = v_today) then
    raise exception 'today is already a rest or busy day';
  end if;
  insert into public.rest_days (user_id, day, kind) values (v_uid, v_today, 'rest');
  delete from public.daily_quests where user_id = v_uid and day = v_today and status = 'open';
end $$;

create function public.set_busy_mode(p_days integer)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_today date := public.pkt_today();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_days not between 0 and 14 then raise exception 'busy mode is 1-14 days (0 turns it off)'; end if;
  perform private.ensure_player(v_uid);
  -- Future busy days are cleared (today stays as it is if already busy).
  delete from public.rest_days where user_id = v_uid and kind = 'busy' and day > v_today;
  if p_days = 0 then
    update public.user_settings set busy_until = null where user_id = v_uid;
    return;
  end if;
  insert into public.rest_days (user_id, day, kind)
  select v_uid, d::date, 'busy' from generate_series(v_today, v_today + p_days - 1, interval '1 day') d
  on conflict (user_id, day) do nothing;
  update public.user_settings set busy_until = v_today + p_days - 1 where user_id = v_uid;
end $$;

create function public.set_focus_stats(p_stats text[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if cardinality(p_stats) <> 3
     or (select count(distinct s) from unnest(p_stats) s) <> 3
     or exists (select 1 from unnest(p_stats) s
                where s not in (select code from public.stat_defs where is_public)) then
    raise exception 'choose 3 different stats';
  end if;
  perform private.ensure_player(auth.uid());
  update public.user_settings set focus_stats = p_stats, updated_at = now() where user_id = auth.uid();
end $$;

-- ---------------------------------------------------------------- grants
revoke execute on all functions in schema private from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'my_today()', 'complete_quest(bigint)', 'start_focus(integer, text)', 'finish_focus(bigint)',
    'abandon_focus(bigint)', 'log_reading(integer, text)', 'check_in_wake()', 'add_quit_habit(text)',
    'claim_quit_day(bigint)', 'reset_quit_habit(bigint)', 'archive_quit_habit(bigint)',
    'take_rest_day()', 'set_busy_mode(integer)', 'set_focus_stats(text[])'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
