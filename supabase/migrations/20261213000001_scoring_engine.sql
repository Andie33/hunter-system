-- M2: scoring engine, stats, classes, ranks, Awakening.
--
-- Security model (see CLAUDE.md):
--  * Clients can only SELECT their own rows in user_stats / xp_logs / daily_progress.
--  * All XP changes go through private.award_xp(), which lives in the `private` schema
--    (not exposed over the API, no grants). Clients reach it only through public RPCs
--    that validate input: complete_awakening(), complete_tutorial().
--  * Randomness (critical hits) and the Asia/Karachi "day" are computed here.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- ---------------------------------------------------------------- reference data
create table public.stat_defs (
  code          text primary key,
  name          text not null,
  description   text not null,
  sort_order    smallint not null,
  is_public     boolean not null default true,   -- BAL is hidden
  ladder_weight numeric(3,2) not null default 1.0
);

create table public.classes (
  code        text primary key,
  name        text not null,
  stat_a      text not null references public.stat_defs(code),
  stat_b      text not null references public.stat_defs(code),
  description text not null,
  unique (stat_a, stat_b)
);

-- Rank by level (same scale for stat levels and Hunter Level).
create table public.rank_thresholds (
  rank      text primary key check (rank in ('E','D','C','B','A','S')),
  min_level integer not null unique,
  sort_order smallint not null
);

create table public.app_settings (
  key   text primary key,
  value jsonb not null
);

create table public.tutorial_quests (
  code      text primary key,
  stat_code text not null references public.stat_defs(code),
  xp        integer not null check (xp between 1 and 200),
  title     text not null,
  subtitle  text not null,
  sort_order smallint not null
);

alter table public.stat_defs       enable row level security;
alter table public.classes         enable row level security;
alter table public.rank_thresholds enable row level security;
alter table public.app_settings    enable row level security;
alter table public.tutorial_quests enable row level security;
create policy "read" on public.stat_defs       for select to authenticated using (true);
create policy "read" on public.classes         for select to authenticated using (true);
create policy "read" on public.rank_thresholds for select to authenticated using (true);
create policy "read" on public.app_settings    for select to authenticated using (true);
create policy "read" on public.tutorial_quests for select to authenticated using (true);
revoke all on public.stat_defs, public.classes, public.rank_thresholds, public.app_settings,
  public.tutorial_quests from anon, authenticated;
grant select on public.stat_defs, public.classes, public.rank_thresholds, public.app_settings,
  public.tutorial_quests to authenticated;

-- ---------------------------------------------------------------- player state
create table public.user_stats (
  user_id      uuid not null references public.profiles(id) on delete cascade,
  stat_code    text not null references public.stat_defs(code),
  xp           bigint not null default 0 check (xp >= 0),
  level        integer not null default 1,
  rank         text not null default 'E',
  starting_rank text not null default 'E',
  updated_at   timestamptz not null default now(),
  primary key (user_id, stat_code)
);

create table public.xp_logs (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  stat_code   text not null references public.stat_defs(code),
  amount      integer not null,
  base_amount integer not null,
  multiplier  numeric(4,2) not null default 1,
  is_crit     boolean not null default false,
  combo       integer not null default 1,
  was_capped  boolean not null default false,
  source_type text not null,          -- 'awakening' | 'tutorial' | later: 'quest', 'workout', ...
  source_id   text,
  reason      text,                   -- never journal or Deen content
  day         date not null,          -- Asia/Karachi calendar day
  created_at  timestamptz not null default now()
);
create index xp_logs_user_day on public.xp_logs (user_id, day);

create table public.daily_progress (
  user_id        uuid not null references public.profiles(id) on delete cascade,
  day            date not null,
  xp_earned      integer not null default 0,   -- capped XP only
  actions        integer not null default 0,
  combo          integer not null default 0,
  last_action_at timestamptz,
  primary key (user_id, day)
);

create table public.awakening_results (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  answers    jsonb not null,
  created_at timestamptz not null default now()
);

create table public.tutorial_completions (
  user_id      uuid not null references public.profiles(id) on delete cascade,
  quest_code   text not null references public.tutorial_quests(code),
  completed_at timestamptz not null default now(),
  primary key (user_id, quest_code)
);

-- Personal preferences: the client may read/write its own row directly (no scoring impact).
create table public.user_settings (
  user_id      uuid primary key references public.profiles(id) on delete cascade,
  sfx_on       boolean not null default true,
  haptics_on   boolean not null default true,
  deen_enabled boolean not null default false,
  updated_at   timestamptz not null default now()
);

alter table public.user_stats           enable row level security;
alter table public.xp_logs              enable row level security;
alter table public.daily_progress       enable row level security;
alter table public.awakening_results    enable row level security;
alter table public.tutorial_completions enable row level security;
alter table public.user_settings        enable row level security;

create policy "own rows" on public.user_stats           for select to authenticated using (user_id = (select auth.uid()));
create policy "own rows" on public.xp_logs              for select to authenticated using (user_id = (select auth.uid()));
create policy "own rows" on public.daily_progress       for select to authenticated using (user_id = (select auth.uid()));
create policy "own rows" on public.awakening_results    for select to authenticated using (user_id = (select auth.uid()));
create policy "own rows" on public.tutorial_completions for select to authenticated using (user_id = (select auth.uid()));
create policy "own select" on public.user_settings for select to authenticated using (user_id = (select auth.uid()));
create policy "own insert" on public.user_settings for insert to authenticated with check (user_id = (select auth.uid()));
create policy "own update" on public.user_settings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

revoke all on public.user_stats, public.xp_logs, public.daily_progress, public.awakening_results,
  public.tutorial_completions, public.user_settings from anon, authenticated;
grant select on public.user_stats, public.xp_logs, public.daily_progress, public.awakening_results,
  public.tutorial_completions to authenticated;
grant select, insert, update on public.user_settings to authenticated;

-- xp_logs is append-only. Rows may only disappear when their owner's account is deleted.
create function private.xp_logs_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    raise exception 'xp_logs is append-only';
  end if;
  if exists (select 1 from public.profiles p where p.id = old.user_id) then
    raise exception 'xp_logs is append-only';
  end if;
  return old;
end $$;
create trigger xp_logs_append_only before update or delete on public.xp_logs
  for each row execute function private.xp_logs_guard();

-- ---------------------------------------------------------------- math helpers
-- XP curve: going from level L to L+1 costs base*L. Cumulative XP to reach L = base/2 * L*(L-1).
-- Stats use base 100. Hunter Level uses base 100 * (number of public stats), so it tracks the
-- average stat level.
create function public.xp_for_level(p_level integer, p_base integer default 100)
returns bigint language sql immutable set search_path = '' as $$
  select (p_base::bigint * p_level * (p_level - 1)) / 2
$$;

create function public.level_from_xp(p_xp bigint, p_base integer default 100)
returns integer language sql immutable set search_path = '' as $$
  select greatest(1, floor((1 + sqrt(1 + 8.0 * p_xp / p_base)) / 2)::integer)
$$;

create function public.rank_for_level(p_level integer)
returns text language sql stable set search_path = '' as $$
  select r.rank from public.rank_thresholds r where r.min_level <= p_level
  order by r.min_level desc limit 1
$$;

create function public.pkt_today()
returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Karachi')::date
$$;

create function private.setting_num(p_key text, p_default numeric)
returns numeric language sql stable set search_path = '' as $$
  select coalesce((select (s.value #>> '{}')::numeric from public.app_settings s where s.key = p_key), p_default)
$$;

-- ---------------------------------------------------------------- profile refresh
-- Recomputes total XP, Hunter Level, overall rank and class from user_stats.
create function private.refresh_profile(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_before record;
  v_total bigint;
  v_nstats integer;
  v_level integer;
  v_rank text;
  v_class text;
begin
  select hunter_level, overall_rank, class_code into v_before from public.profiles where id = p_user;

  select coalesce(sum(us.xp), 0) into v_total
  from public.user_stats us join public.stat_defs sd on sd.code = us.stat_code
  where us.user_id = p_user and sd.is_public;
  select count(*) into v_nstats from public.stat_defs where is_public;

  v_level := public.level_from_xp(v_total, 100 * v_nstats);
  v_rank := public.rank_for_level(v_level);

  -- Class = top two public stats by XP (ties: stat sort order).
  with top as (
    select us.stat_code
    from public.user_stats us join public.stat_defs sd on sd.code = us.stat_code
    where us.user_id = p_user and sd.is_public
    order by us.xp desc, sd.sort_order asc limit 2)
  select c.code into v_class from public.classes c
  where c.stat_a in (select stat_code from top) and c.stat_b in (select stat_code from top);

  update public.profiles
     set total_xp = v_total, hunter_level = v_level, overall_rank = v_rank,
         class_code = coalesce(v_class, class_code), last_active_at = now()
   where id = p_user;

  return jsonb_build_object(
    'hunter_level_before', v_before.hunter_level, 'hunter_level', v_level,
    'overall_rank_before', v_before.overall_rank, 'overall_rank', v_rank,
    'class_before', v_before.class_code, 'class', coalesce(v_class, v_before.class_code),
    'total_xp', v_total);
end $$;

-- ---------------------------------------------------------------- award_xp
-- The ONLY place XP is granted.
--   p_bonus:  apply combo + critical-hit bonuses
--   p_capped: count toward (and be limited by) the daily XP cap
create function private.award_xp(
  p_user uuid, p_stat text, p_base integer, p_source text, p_source_id text,
  p_reason text, p_bonus boolean default true, p_capped boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_day date := public.pkt_today();
  v_dp public.daily_progress;
  v_cap integer := private.setting_num('daily_xp_cap', 1500)::integer;
  v_combo integer := 1;
  v_mult numeric := 1;
  v_crit boolean := false;
  v_amount integer;
  v_capped boolean := false;
  v_stat_before public.user_stats;
  v_stat_after public.user_stats;
  v_new_xp bigint;
  v_new_level integer;
  v_prof jsonb;
  v_events jsonb := '[]'::jsonb;
begin
  if p_base <= 0 then raise exception 'base XP must be positive'; end if;
  if not exists (select 1 from public.stat_defs where code = p_stat) then
    raise exception 'unknown stat %', p_stat;
  end if;

  -- Serialize awards per player.
  perform 1 from public.profiles where id = p_user for update;
  if not found then raise exception 'unknown player'; end if;

  insert into public.daily_progress (user_id, day) values (p_user, v_day)
  on conflict do nothing;
  select * into v_dp from public.daily_progress where user_id = p_user and day = v_day;

  if p_bonus then
    if v_dp.last_action_at is not null and v_dp.last_action_at > now() - interval '30 minutes' then
      v_combo := v_dp.combo + 1;
    end if;
    v_mult := 1 + least(v_combo - 1, 5) * 0.1;                        -- up to +50%
    v_crit := random() < private.setting_num('crit_chance', 0.10);  -- server-side RNG
  end if;

  v_amount := round(p_base * v_mult * (case when v_crit then 2 else 1 end));

  if p_capped then
    if v_amount > greatest(v_cap - v_dp.xp_earned, 0) then
      v_amount := greatest(v_cap - v_dp.xp_earned, 0);
      v_capped := true;
    end if;
  end if;

  select * into v_stat_before from public.user_stats where user_id = p_user and stat_code = p_stat;
  if not found then
    insert into public.user_stats (user_id, stat_code) values (p_user, p_stat)
    returning * into v_stat_before;
  end if;

  if v_amount > 0 then
    insert into public.xp_logs (user_id, stat_code, amount, base_amount, multiplier, is_crit, combo,
                                was_capped, source_type, source_id, reason, day)
    values (p_user, p_stat, v_amount, p_base, v_mult, v_crit, v_combo, v_capped,
            p_source, p_source_id, p_reason, v_day);

    v_new_xp := v_stat_before.xp + v_amount;
    v_new_level := public.level_from_xp(v_new_xp);
    update public.user_stats
       set xp = v_new_xp, level = v_new_level, rank = public.rank_for_level(v_new_level), updated_at = now()
     where user_id = p_user and stat_code = p_stat
    returning * into v_stat_after;
  else
    v_stat_after := v_stat_before;
  end if;

  update public.daily_progress
     set xp_earned = xp_earned + case when p_capped then v_amount else 0 end,
         actions = actions + 1,
         combo = case when p_bonus then v_combo else combo end,
         last_action_at = case when p_bonus then now() else last_action_at end
   where user_id = p_user and day = v_day
  returning * into v_dp;

  v_prof := private.refresh_profile(p_user);

  if v_stat_after.level > v_stat_before.level then
    v_events := v_events || jsonb_build_object('type', 'stat_level', 'stat', p_stat,
      'from', v_stat_before.level, 'to', v_stat_after.level);
  end if;
  if v_stat_after.rank <> v_stat_before.rank then
    v_events := v_events || jsonb_build_object('type', 'stat_rank', 'stat', p_stat,
      'from', v_stat_before.rank, 'to', v_stat_after.rank);
  end if;
  if (v_prof->>'hunter_level')::int > (v_prof->>'hunter_level_before')::int then
    v_events := v_events || jsonb_build_object('type', 'hunter_level',
      'from', v_prof->'hunter_level_before', 'to', v_prof->'hunter_level');
  end if;
  if v_prof->>'overall_rank' <> v_prof->>'overall_rank_before' then
    v_events := v_events || jsonb_build_object('type', 'overall_rank',
      'from', v_prof->'overall_rank_before', 'to', v_prof->'overall_rank');
  end if;
  if v_prof->>'class' is distinct from v_prof->>'class_before' and v_prof->>'class_before' is not null then
    v_events := v_events || jsonb_build_object('type', 'class_change',
      'from', v_prof->'class_before', 'to', v_prof->'class');
  end if;

  return jsonb_build_object(
    'stat', p_stat, 'base', p_base, 'awarded', v_amount, 'multiplier', v_mult,
    'crit', v_crit, 'combo', v_combo, 'capped', v_capped,
    'daily_xp', v_dp.xp_earned, 'daily_cap', v_cap,
    'stat_xp', v_stat_after.xp, 'stat_level', v_stat_after.level, 'stat_rank', v_stat_after.rank,
    'hunter_level', v_prof->'hunter_level', 'overall_rank', v_prof->'overall_rank',
    'total_xp', v_prof->'total_xp', 'events', v_events);
end $$;

-- ---------------------------------------------------------------- Awakening
-- Answers: {"<question_code>": 0..3, ...}. Scored here, never on the client.
create function public.complete_awakening(p_answers jsonb, p_main_goal text, p_deen_enabled boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_q record;
  v_stat record;
  v_avg numeric;
  v_rank text;
  v_level integer;
  v_xp bigint;
  v_results jsonb := '[]'::jsonb;
  v_prof jsonb;
  v_map constant jsonb := '{"pushups":"STR","workouts":"STR","cardio":"AGI","reading":"INT",
    "study":"INT","sleep":"VIT","screen":"DIS","wake":"DIS","journal":"WIS","social":"CHA",
    "money":"WLT","create":"CRF"}';
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if (select awakened_at from public.profiles where id = v_uid) is not null then
    raise exception 'already awakened';
  end if;
  if p_main_goal is null or char_length(trim(p_main_goal)) not between 1 and 200 then
    raise exception 'main goal required (1-200 chars)';
  end if;

  -- Question → stat mapping (question texts live in the app).
  if jsonb_typeof(p_answers) <> 'object'
     or (select count(*) from jsonb_object_keys(p_answers)) <> (select count(*) from jsonb_object_keys(v_map)) then
    raise exception 'unexpected answers';
  end if;
  for v_q in select key as code from jsonb_each_text(v_map) loop
    if not (p_answers ? v_q.code)
       or jsonb_typeof(p_answers->v_q.code) <> 'number'
       or (p_answers->>v_q.code)::numeric not in (0,1,2,3) then
      raise exception 'invalid answer for %', v_q.code;
    end if;
  end loop;

  insert into public.awakening_results (user_id, answers) values (v_uid, p_answers);

  -- Starting rank per stat: average score <1.5 → E, <2.5 → D, else C (B+ must be earned).
  for v_stat in
    select sd.code, sd.sort_order,
           coalesce(avg((p_answers->>q.key)::numeric), 0) as score
    from public.stat_defs sd left join jsonb_each_text(v_map) q on q.value = sd.code
    where sd.is_public group by sd.code, sd.sort_order order by sd.sort_order
  loop
    v_avg := v_stat.score;
    if v_avg < 1.5 then
      v_rank := 'E'; v_level := 1 + round(v_avg)::int;
    elsif v_avg < 2.5 then
      v_rank := 'D'; v_level := 5 + round((v_avg - 1.5) * 4)::int;
    else
      v_rank := 'C'; v_level := 15 + round((v_avg - 2.5) * 8)::int;
    end if;
    v_xp := public.xp_for_level(v_level);

    insert into public.user_stats (user_id, stat_code, starting_rank) values (v_uid, v_stat.code, v_rank)
    on conflict (user_id, stat_code) do update set starting_rank = excluded.starting_rank;

    if v_xp > 0 then
      perform private.award_xp(v_uid, v_stat.code, v_xp::int, 'awakening', null,
                               'Awakening assessment', false, false);
    end if;
    v_results := v_results || jsonb_build_object('stat', v_stat.code, 'rank', v_rank, 'level', v_level);
  end loop;

  update public.profiles set awakened_at = now(), main_goal = trim(p_main_goal) where id = v_uid;
  insert into public.user_settings (user_id, deen_enabled) values (v_uid, coalesce(p_deen_enabled, false))
  on conflict (user_id) do update set deen_enabled = excluded.deen_enabled, updated_at = now();

  v_prof := private.refresh_profile(v_uid);
  -- Awakening itself starts the player fresh: no level-up spam for the starting XP.
  update public.daily_progress set combo = 0, last_action_at = null
   where user_id = v_uid and day = public.pkt_today();

  return jsonb_build_object(
    'stats', v_results,
    'hunter_level', v_prof->'hunter_level', 'overall_rank', v_prof->'overall_rank',
    'class', v_prof->'class', 'total_xp', v_prof->'total_xp');
end $$;

-- ---------------------------------------------------------------- tutorial quests
create function public.complete_tutorial(p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_q public.tutorial_quests;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if (select awakened_at from public.profiles where id = v_uid) is null then
    raise exception 'complete the Awakening first';
  end if;
  select * into v_q from public.tutorial_quests where code = p_code;
  if not found then raise exception 'unknown quest'; end if;

  insert into public.tutorial_completions (user_id, quest_code) values (v_uid, p_code)
  on conflict do nothing;
  if not found then raise exception 'already completed'; end if;

  return private.award_xp(v_uid, v_q.stat_code, v_q.xp, 'tutorial', p_code, v_q.title, true, true);
end $$;

-- ---------------------------------------------------------------- dashboard (read-only)
-- One round trip for the home screen. Runs as the caller, so RLS applies.
create function public.my_dashboard()
returns jsonb language sql stable security invoker set search_path = '' as $$
  with me as (select * from public.profiles where id = auth.uid()),
  n as (select count(*)::int as n from public.stat_defs where is_public),
  today as (select * from public.daily_progress
            where user_id = auth.uid() and day = public.pkt_today())
  select jsonb_build_object(
    'profile', (select jsonb_build_object(
        'display_name', me.display_name, 'username', me.username, 'main_goal', me.main_goal,
        'hunter_level', me.hunter_level, 'overall_rank', me.overall_rank, 'total_xp', me.total_xp,
        'signup_number', me.signup_number, 'awakened', me.awakened_at is not null,
        'class_code', me.class_code,
        'class_name', (select c.name from public.classes c where c.code = me.class_code),
        'level_xp', me.total_xp - public.xp_for_level(me.hunter_level, 100 * n.n),
        'level_xp_needed', public.xp_for_level(me.hunter_level + 1, 100 * n.n)
                           - public.xp_for_level(me.hunter_level, 100 * n.n))
      from me, n),
    'stats', coalesce((select jsonb_agg(jsonb_build_object(
        'code', sd.code, 'name', sd.name, 'xp', coalesce(us.xp, 0),
        'level', coalesce(us.level, 1), 'rank', coalesce(us.rank, 'E'),
        'level_xp', coalesce(us.xp, 0) - public.xp_for_level(coalesce(us.level, 1)),
        'level_xp_needed', public.xp_for_level(coalesce(us.level, 1) + 1) - public.xp_for_level(coalesce(us.level, 1)))
        order by sd.sort_order)
      from public.stat_defs sd
      left join public.user_stats us on us.stat_code = sd.code and us.user_id = auth.uid()
      where sd.is_public), '[]'::jsonb),
    'today', jsonb_build_object(
        'xp', coalesce((select xp_earned from today), 0),
        'cap', private_cap.v,
        'combo', coalesce((select combo from today), 0)),
    'tutorial', coalesce((select jsonb_agg(jsonb_build_object(
        'code', t.code, 'stat', t.stat_code, 'xp', t.xp, 'title', t.title, 'subtitle', t.subtitle,
        'done', exists (select 1 from public.tutorial_completions tc
                        where tc.user_id = auth.uid() and tc.quest_code = t.code))
        order by t.sort_order) from public.tutorial_quests t), '[]'::jsonb),
    'settings', (select jsonb_build_object('sfx_on', s.sfx_on, 'haptics_on', s.haptics_on,
                                           'deen_enabled', s.deen_enabled)
                 from public.user_settings s where s.user_id = auth.uid())
  )
  from (select coalesce((select (value #>> '{}')::int from public.app_settings where key = 'daily_xp_cap'), 1500) as v) private_cap
$$;

-- ---------------------------------------------------------------- grants
revoke execute on all functions in schema private from public, anon, authenticated;
revoke execute on function public.complete_awakening(jsonb, text, boolean) from public, anon;
revoke execute on function public.complete_tutorial(text) from public, anon;
revoke execute on function public.my_dashboard() from public, anon;
grant execute on function public.complete_awakening(jsonb, text, boolean) to authenticated;
grant execute on function public.complete_tutorial(text) to authenticated;
grant execute on function public.my_dashboard() to authenticated;
