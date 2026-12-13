-- M5: procrastination boss, dungeons, titles (with small XP multipliers), reward chests,
-- cosmetics + simple avatar, end-of-day recap.
-- All randomness (boss crits, chest drops) is server-side. Rewards only come from RPCs here.

-- ---------------------------------------------------------------- titles
create table public.titles (
  code        text primary key,
  name        text not null,
  description text not null,
  xp_mult     numeric(4,2) not null default 1 check (xp_mult between 1 and 1.10),
  stat_code   text references public.stat_defs(code),   -- null = all stats
  rule        text not null,   -- launch | best_streak | bosses | dungeons | dungeon | hunter_level | workouts | pages | focus_min | journals
  rule_value  integer not null default 0,
  rule_ref    text,            -- e.g. dungeon code for rule 'dungeon'
  sort_order  integer not null default 0
);
create table public.user_titles (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  title_code text not null references public.titles(code),
  earned_at  timestamptz not null default now(),
  primary key (user_id, title_code)
);
alter table public.profiles add column equipped_title text references public.titles(code);

-- ---------------------------------------------------------------- cosmetics + avatar
create table public.cosmetics (
  code     text primary key,
  slot     text not null check (slot in ('skin','hair','hair_color','beard','outfit','outfit_color','headwear','aura','background','frame')),
  name     text not null,
  rarity   text not null check (rarity in ('basic','common','rare','epic','launch')),
  min_rank text not null default 'E' references public.rank_thresholds(rank),
  color    text,                 -- hex for colours / tints
  sort_order integer not null default 0
);
create table public.inventory (
  user_id       uuid not null references public.profiles(id) on delete cascade,
  cosmetic_code text not null references public.cosmetics(code),
  source        text not null,
  acquired_at   timestamptz not null default now(),
  primary key (user_id, cosmetic_code)
);
create table public.avatars (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  config     jsonb not null,
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------- chests
create table public.chests (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  rarity     text not null check (rarity in ('common','rare','epic')),
  source     text not null,      -- day | boss | dungeon | level
  source_id  text not null,
  earned_at  timestamptz not null default now(),
  opened_at  timestamptz,
  reward     jsonb,
  unique (user_id, source, source_id)
);

-- ---------------------------------------------------------------- tasks + bosses
create table public.tasks (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  title          text not null check (length(title) between 1 and 80),
  due_day        date not null,
  postpone_count integer not null default 0,
  status         text not null default 'open' check (status in ('open','done','dropped')),
  is_boss        boolean not null default false,
  boss_hp        integer not null default 0,
  boss_max_hp    integer not null default 0,
  boss_since     date,
  boss_grown_day date,
  created_at     timestamptz not null default now(),
  done_at        timestamptz
);
create index tasks_user_open on public.tasks (user_id) where status = 'open';
create table public.task_subtasks (
  id         bigint generated always as identity primary key,
  task_id    bigint not null references public.tasks(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  title      text not null check (length(title) between 1 and 80),
  done       boolean not null default false,
  damage     integer
);

-- ---------------------------------------------------------------- dungeons
create table public.dungeons (
  code        text primary key,
  name        text not null,
  description text not null,
  stat_code   text not null references public.stat_defs(code),
  floors      integer not null check (floors between 3 and 60),
  daily_task  text not null,
  boss_task   text not null,
  floor_xp    integer not null,
  reward_xp   integer not null,
  title_code  text references public.titles(code),
  min_rank    text not null default 'E' references public.rank_thresholds(rank),
  sort_order  integer not null default 0
);
create table public.dungeon_runs (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  dungeon_code   text not null references public.dungeons(code),
  started_day    date not null,
  floor          integer not null default 0,     -- floors cleared
  last_clear_day date,
  status         text not null default 'active' check (status in ('active','cleared','failed','left')),
  ended_at       timestamptz
);
create unique index dungeon_runs_one_active on public.dungeon_runs (user_id, dungeon_code) where status = 'active';

-- ---------------------------------------------------------------- RLS
do $$
declare t text;
begin
  foreach t in array array['titles','cosmetics','dungeons'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "read" on public.%I for select to authenticated using (true)', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  foreach t in array array['user_titles','inventory','avatars','chests','tasks','task_subtasks','dungeon_runs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "own rows" on public.%I for select to authenticated using (user_id = (select auth.uid()))', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------- title checks
-- Grants every title whose rule the player now meets. Returns 'title' events.
create function private.check_titles(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_t public.titles;
  v_ok boolean;
  v_events jsonb := '[]'::jsonb;
begin
  for v_t in select * from public.titles t
             where t.rule <> 'dungeon'
               and not exists (select 1 from public.user_titles ut where ut.user_id = p_user and ut.title_code = t.code) loop
    v_ok := case v_t.rule
      when 'launch' then (select signup_number <= v_t.rule_value and not is_bot from public.profiles where id = p_user)
      when 'best_streak' then coalesce((select best from public.user_streaks where user_id = p_user), 0) >= v_t.rule_value
      when 'bosses' then (select count(*) from public.tasks where user_id = p_user and is_boss and status = 'done') >= v_t.rule_value
      when 'dungeons' then (select count(*) from public.dungeon_runs where user_id = p_user and status = 'cleared') >= v_t.rule_value
      when 'hunter_level' then (select hunter_level from public.profiles where id = p_user) >= v_t.rule_value
      when 'workouts' then (select count(*) from public.workouts where user_id = p_user) >= v_t.rule_value
      when 'pages' then (select coalesce(sum(pages), 0) from public.reading_logs where user_id = p_user) >= v_t.rule_value
      when 'focus_min' then (select coalesce(sum(planned_min), 0) from public.focus_sessions
                             where user_id = p_user and status = 'done') >= v_t.rule_value
      when 'journals' then (select count(*) from public.journal_log where user_id = p_user and verified) >= v_t.rule_value
      else false
    end;
    if coalesce(v_ok, false) then
      insert into public.user_titles (user_id, title_code) values (p_user, v_t.code) on conflict do nothing;
      v_events := v_events || jsonb_build_object('type', 'title', 'stat', null, 'from', '', 'to', v_t.name);
    end if;
  end loop;
  -- launch frame comes with the launch titles
  if exists (select 1 from public.user_titles where user_id = p_user and title_code = 'founding_hunter') then
    insert into public.inventory (user_id, cosmetic_code, source) values (p_user, 'frame_founder', 'launch')
    on conflict do nothing;
  end if;
  return v_events;
end $$;

-- Hook run at the end of every award_xp. M5: title unlocks. (M6 adds the feed.)
create function private.after_award(p_user uuid, p_stat text, p_amount integer, p_source text, p_events jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return private.check_titles(p_user);
end $$;

create or replace function private.award_xp(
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
  v_tmult numeric := 1;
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

  -- Equipped title: small XP multiplier (all stats, or one stat).
  select t.xp_mult into v_tmult
  from public.profiles p join public.titles t on t.code = p.equipped_title
  where p.id = p_user and (t.stat_code is null or t.stat_code = p_stat);
  v_mult := v_mult * coalesce(v_tmult, 1);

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

  v_events := v_events || private.after_award(p_user, p_stat, v_amount, p_source, v_events);

  return jsonb_build_object(
    'stat', p_stat, 'base', p_base, 'awarded', v_amount, 'multiplier', v_mult,
    'crit', v_crit, 'combo', v_combo, 'capped', v_capped,
    'daily_xp', v_dp.xp_earned, 'daily_cap', v_cap,
    'stat_xp', v_stat_after.xp, 'stat_level', v_stat_after.level, 'stat_rank', v_stat_after.rank,
    'hunter_level', v_prof->'hunter_level', 'overall_rank', v_prof->'overall_rank',
    'total_xp', v_prof->'total_xp', 'events', v_events);
end $$;

-- ---------------------------------------------------------------- chests
create function private.grant_chest(p_user uuid, p_rarity text, p_source text, p_source_id text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  insert into public.chests (user_id, rarity, source, source_id) values (p_user, p_rarity, p_source, p_source_id)
  on conflict do nothing;
  return found;
end $$;

-- Lazy grants: a common chest for every cleared day (today included once cleared).
create function private.grant_pending(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_today date := public.pkt_today();
  v_d record;
  v_rest text;
  v_quota integer;
begin
  for v_d in select day from public.day_results
             where user_id = p_user and result = 'cleared' and day > v_today - 14 loop
    perform private.grant_chest(p_user, 'common', 'day', v_d.day::text);
  end loop;
  select kind into v_rest from public.rest_days where user_id = p_user and day = v_today;
  v_quota := case when v_rest = 'busy' then 1 when v_rest = 'rest' then 99 else 3 end;
  if (select count(*) from public.daily_quests where user_id = p_user and day = v_today and status = 'done') >= v_quota then
    perform private.grant_chest(p_user, 'common', 'day', v_today::text);
  end if;
  perform private.check_titles(p_user);
end $$;

create function public.open_chest(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_c public.chests;
  v_roll numeric := random();
  v_want text;
  v_cos public.cosmetics;
  v_reward jsonb;
  v_award jsonb;
  v_stat text;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  select * into v_c from public.chests where id = p_id and user_id = v_uid for update;
  if not found then raise exception 'chest not found'; end if;
  if v_c.opened_at is not null then raise exception 'already opened'; end if;

  v_want := case v_c.rarity
    when 'common' then case when v_roll < 0.70 then 'common' when v_roll < 0.95 then 'rare' else 'epic' end
    when 'rare'   then case when v_roll < 0.50 then 'common' when v_roll < 0.90 then 'rare' else 'epic' end
    else case when v_roll < 0.60 then 'rare' else 'epic' end
  end;
  -- an unowned cosmetic of that rarity, else any unowned droppable one
  select c.* into v_cos from public.cosmetics c
  where c.rarity in ('common','rare','epic')
    and not exists (select 1 from public.inventory i where i.user_id = v_uid and i.cosmetic_code = c.code)
  order by (c.rarity = v_want) desc, random() limit 1;

  if v_cos.code is not null then
    insert into public.inventory (user_id, cosmetic_code, source) values (v_uid, v_cos.code, 'chest');
    v_reward := jsonb_build_object('type', 'cosmetic', 'code', v_cos.code, 'name', v_cos.name,
                                   'slot', v_cos.slot, 'rarity', v_cos.rarity, 'min_rank', v_cos.min_rank);
  else
    -- collection complete: bonus XP to the weakest public stat
    select us.stat_code into v_stat from public.user_stats us join public.stat_defs sd on sd.code = us.stat_code
    where us.user_id = v_uid and sd.is_public order by us.xp, random() limit 1;
    v_award := private.award_xp(v_uid, coalesce(v_stat, 'DIS'),
                                case v_c.rarity when 'epic' then 150 when 'rare' then 80 else 40 end,
                                'chest', v_c.id::text, 'Chest bonus', false, true);
    v_reward := jsonb_build_object('type', 'xp', 'award', v_award);
  end if;
  update public.chests set opened_at = now(), reward = v_reward where id = v_c.id;
  return v_reward;
end $$;

-- ---------------------------------------------------------------- avatar
create function public.save_avatar(p_config jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_slot text;
  v_code text;
  v_cos public.cosmetics;
  v_rank text;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if jsonb_typeof(p_config) <> 'object' then raise exception 'bad avatar'; end if;
  select overall_rank into v_rank from public.profiles where id = v_uid;
  for v_slot, v_code in select key, value from jsonb_each_text(p_config) loop
    if v_code is null or v_code = '' then continue; end if;
    select * into v_cos from public.cosmetics where code = v_code;
    if not found or v_cos.slot <> v_slot then raise exception 'unknown item % for %', v_code, v_slot; end if;
    if v_cos.rarity <> 'basic' and not exists (
        select 1 from public.inventory where user_id = v_uid and cosmetic_code = v_code) then
      raise exception 'you do not own %', v_cos.name;
    end if;
    if private.rank_order(v_rank) < private.rank_order(v_cos.min_rank) then
      raise exception '% needs %-Rank', v_cos.name, v_cos.min_rank;
    end if;
  end loop;
  insert into public.avatars (user_id, config) values (v_uid, p_config)
  on conflict (user_id) do update set config = excluded.config, updated_at = now();
end $$;

create function public.equip_title(p_code text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_code is not null and not exists (select 1 from public.user_titles where user_id = v_uid and title_code = p_code) then
    raise exception 'title not earned';
  end if;
  update public.profiles set equipped_title = p_code where id = v_uid;
end $$;

-- Everything the rewards screens need.
create function public.my_rewards()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.grant_pending(v_uid);
  return jsonb_build_object(
    'chests', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'rarity', rarity, 'source', source) order by id)
                        from public.chests where user_id = v_uid and opened_at is null), '[]'::jsonb),
    'titles', (select jsonb_agg(jsonb_build_object('code', t.code, 'name', t.name, 'description', t.description,
                      'xp_mult', t.xp_mult, 'stat', t.stat_code, 'earned', ut.user_id is not null,
                      'equipped', p.equipped_title = t.code) order by ut.user_id is null, t.sort_order)
               from public.titles t
               cross join (select equipped_title from public.profiles where id = v_uid) p
               left join public.user_titles ut on ut.title_code = t.code and ut.user_id = v_uid),
    'cosmetics', (select jsonb_agg(jsonb_build_object('code', c.code, 'slot', c.slot, 'name', c.name, 'rarity', c.rarity,
                         'min_rank', c.min_rank, 'color', c.color,
                         'owned', c.rarity = 'basic' or i.user_id is not null) order by c.slot, c.sort_order)
                  from public.cosmetics c
                  left join public.inventory i on i.cosmetic_code = c.code and i.user_id = v_uid),
    'avatar', (select config from public.avatars where user_id = v_uid),
    'rank', (select overall_rank from public.profiles where id = v_uid)
  );
end $$;

-- ---------------------------------------------------------------- tasks + procrastination boss
-- Overdue open tasks count as postponed each day; 3+ postpones turn a task into a boss,
-- and a boss grows 15 HP per day (max 300).
create function private.tick_tasks(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_today date := public.pkt_today();
begin
  update public.tasks
     set postpone_count = postpone_count + (v_today - due_day), due_day = v_today
   where user_id = p_user and status = 'open' and due_day < v_today;
  update public.tasks
     set is_boss = true, boss_max_hp = 100, boss_hp = 100, boss_since = v_today, boss_grown_day = v_today
   where user_id = p_user and status = 'open' and not is_boss and postpone_count >= 3;
  update public.tasks
     set boss_max_hp = least(300, boss_max_hp + 15 * (v_today - boss_grown_day)),
         boss_hp = least(300, boss_hp + 15 * (v_today - boss_grown_day)),
         boss_grown_day = v_today
   where user_id = p_user and status = 'open' and is_boss and boss_grown_day < v_today;
end $$;

create function public.my_tasks()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.tick_tasks(v_uid);
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', t.id, 'title', t.title, 'due_day', t.due_day, 'postpones', t.postpone_count, 'is_boss', t.is_boss,
      'hp', t.boss_hp, 'max_hp', t.boss_max_hp, 'boss_days', public.pkt_today() - t.boss_since,
      'subtasks', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'title', s.title, 'done', s.done) order by s.id)
                            from public.task_subtasks s where s.task_id = t.id), '[]'::jsonb))
      order by t.is_boss desc, t.due_day, t.id)
    from public.tasks t where t.user_id = v_uid and t.status = 'open'), '[]'::jsonb);
end $$;

create function public.add_task(p_title text, p_due date default null)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_id bigint;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if (select count(*) from public.tasks where user_id = v_uid and status = 'open') >= 30 then
    raise exception 'too many open tasks (30)';
  end if;
  insert into public.tasks (user_id, title, due_day)
  values (v_uid, trim(p_title), greatest(coalesce(p_due, public.pkt_today()), public.pkt_today()))
  returning id into v_id;
  return v_id;
end $$;

create function public.postpone_task(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  update public.tasks set postpone_count = postpone_count + 1, due_day = due_day + 1
   where id = p_id and user_id = v_uid and status = 'open';
  if not found then raise exception 'task not found'; end if;
  perform private.tick_tasks(v_uid);
end $$;

create function public.drop_task(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.tasks set status = 'dropped', done_at = now()
   where id = p_id and user_id = auth.uid() and status = 'open';
end $$;

create function public.add_subtask(p_task bigint, p_title text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if not exists (select 1 from public.tasks where id = p_task and user_id = v_uid and status = 'open') then
    raise exception 'task not found';
  end if;
  if (select count(*) from public.task_subtasks where task_id = p_task) >= 12 then raise exception 'max 12 steps'; end if;
  insert into public.task_subtasks (task_id, user_id, title) values (p_task, v_uid, trim(p_title));
end $$;

-- A finished step hits the boss: max HP / (steps + 1), at least 15, 10% crit for x2.
create function public.complete_subtask(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_s public.task_subtasks;
  v_t public.tasks;
  v_dmg integer := 0;
  v_crit boolean := false;
  v_award jsonb := null;
begin
  select * into v_s from public.task_subtasks where id = p_id and user_id = v_uid for update;
  if not found or v_s.done then raise exception 'step not found or done'; end if;
  select * into v_t from public.tasks where id = v_s.task_id for update;
  if v_t.status <> 'open' then raise exception 'task closed'; end if;
  if v_t.is_boss then
    v_crit := random() < private.setting_num('crit_chance', 0.10);
    v_dmg := greatest(15, ceil(v_t.boss_max_hp::numeric / ((select count(*) from public.task_subtasks where task_id = v_t.id) + 1)))::int
             * case when v_crit then 2 else 1 end;
    -- steps can't finish a boss: the final blow is doing the task itself
    update public.tasks set boss_hp = greatest(1, boss_hp - v_dmg) where id = v_t.id;
  end if;
  update public.task_subtasks set done = true, damage = v_dmg where id = p_id;
  -- each step earns a little Discipline (first 10 steps a day)
  if (select count(*) from public.xp_logs where user_id = v_uid and day = public.pkt_today() and source_type = 'task_step') < 10 then
    v_award := private.award_xp(v_uid, 'DIS', 10, 'task_step', p_id::text, v_s.title, true, true)
               || jsonb_build_object('quest_title', v_s.title);
  end if;
  return jsonb_build_object('damage', v_dmg, 'crit', v_crit, 'award', v_award,
                            'hp', (select boss_hp from public.tasks where id = v_t.id));
end $$;

create function public.complete_task(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_t public.tasks;
  v_award jsonb := null;
  v_base integer;
begin
  select * into v_t from public.tasks where id = p_id and user_id = v_uid and status = 'open' for update;
  if not found then raise exception 'task not found'; end if;
  update public.tasks set status = 'done', done_at = now(), boss_hp = 0 where id = p_id;
  if v_t.is_boss then
    v_base := 100 + v_t.boss_max_hp / 2;
    v_award := private.award_xp(v_uid, 'DIS', v_base, 'boss', p_id::text, 'Boss defeated: ' || v_t.title, true, true)
               || jsonb_build_object('quest_title', 'Boss defeated: ' || v_t.title);
    perform private.grant_chest(v_uid, 'epic', 'boss', p_id::text);
  elsif (select count(*) from public.xp_logs where user_id = v_uid and day = public.pkt_today() and source_type = 'task') < 5 then
    v_award := private.award_xp(v_uid, 'DIS', 25, 'task', p_id::text, v_t.title, true, true)
               || jsonb_build_object('quest_title', v_t.title);
  end if;
  return jsonb_build_object('boss', v_t.is_boss, 'award', v_award, 'chest', v_t.is_boss);
end $$;

-- ---------------------------------------------------------------- dungeons
create function private.tick_dungeons(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- a missed day (no clear yesterday or today) fails the run
  update public.dungeon_runs
     set status = 'failed', ended_at = now()
   where user_id = p_user and status = 'active'
     and coalesce(last_clear_day, started_day - 1) < public.pkt_today() - 1;
end $$;

create function public.my_dungeons()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_rank text;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.tick_dungeons(v_uid);
  select overall_rank into v_rank from public.profiles where id = v_uid;
  return jsonb_build_object(
    'dungeons', (select jsonb_agg(jsonb_build_object(
        'code', d.code, 'name', d.name, 'description', d.description, 'stat', d.stat_code, 'floors', d.floors,
        'daily_task', d.daily_task, 'boss_task', d.boss_task, 'floor_xp', d.floor_xp, 'reward_xp', d.reward_xp,
        'title', (select name from public.titles where code = d.title_code), 'min_rank', d.min_rank,
        'locked', private.rank_order(v_rank) < private.rank_order(d.min_rank),
        'cleared_before', exists (select 1 from public.dungeon_runs r where r.user_id = v_uid and r.dungeon_code = d.code and r.status = 'cleared'),
        'run', (select jsonb_build_object('id', r.id, 'floor', r.floor, 'started_day', r.started_day,
                       'cleared_today', r.last_clear_day = public.pkt_today())
                from public.dungeon_runs r where r.user_id = v_uid and r.dungeon_code = d.code and r.status = 'active'))
        order by d.sort_order)
      from public.dungeons d),
    'recent_fail', (select jsonb_build_object('name', d.name, 'floor', r.floor)
                    from public.dungeon_runs r join public.dungeons d on d.code = r.dungeon_code
                    where r.user_id = v_uid and r.status = 'failed' and r.ended_at > now() - interval '1 day'
                    order by r.ended_at desc limit 1)
  );
end $$;

create function public.enter_dungeon(p_code text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_d public.dungeons;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.tick_dungeons(v_uid);
  select * into v_d from public.dungeons where code = p_code;
  if not found then raise exception 'unknown dungeon'; end if;
  if private.rank_order((select overall_rank from public.profiles where id = v_uid)) < private.rank_order(v_d.min_rank) then
    raise exception 'this gate needs %-Rank', v_d.min_rank;
  end if;
  if (select count(*) from public.dungeon_runs where user_id = v_uid and status = 'active') >= 2 then
    raise exception 'you can be in 2 dungeons at once';
  end if;
  insert into public.dungeon_runs (user_id, dungeon_code, started_day) values (v_uid, p_code, public.pkt_today());
exception when unique_violation then raise exception 'already inside this dungeon';
end $$;

create function public.leave_dungeon(p_run bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.dungeon_runs set status = 'left', ended_at = now()
   where id = p_run and user_id = auth.uid() and status = 'active';
end $$;

create function public.clear_dungeon_floor(p_run bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_r public.dungeon_runs;
  v_d public.dungeons;
  v_award jsonb;
  v_boss boolean;
  v_events jsonb := '[]'::jsonb;
begin
  perform private.tick_dungeons(v_uid);
  select * into v_r from public.dungeon_runs where id = p_run and user_id = v_uid for update;
  if not found or v_r.status <> 'active' then raise exception 'run not active'; end if;
  if v_r.last_clear_day = v_today then raise exception 'one floor per day'; end if;
  select * into v_d from public.dungeons where code = v_r.dungeon_code;
  v_boss := v_r.floor + 1 >= v_d.floors;
  update public.dungeon_runs
     set floor = floor + 1, last_clear_day = v_today,
         status = case when v_boss then 'cleared' else 'active' end,
         ended_at = case when v_boss then now() end
   where id = p_run;
  if v_boss then
    if v_d.title_code is not null then
      insert into public.user_titles (user_id, title_code) values (v_uid, v_d.title_code) on conflict do nothing;
      if found then
        v_events := jsonb_build_array(jsonb_build_object('type', 'title', 'stat', null, 'from', '',
                                                         'to', (select name from public.titles where code = v_d.title_code)));
      end if;
    end if;
    perform private.grant_chest(v_uid, 'rare', 'dungeon', p_run::text);
    v_award := private.award_xp(v_uid, v_d.stat_code, v_d.reward_xp, 'dungeon', p_run::text,
                                'Dungeon cleared: ' || v_d.name, true, true)
               || jsonb_build_object('quest_title', 'Dungeon cleared: ' || v_d.name);
  else
    v_award := private.award_xp(v_uid, v_d.stat_code, v_d.floor_xp, 'dungeon_floor', p_run::text,
                                format('%s, floor %s', v_d.name, v_r.floor + 1), true, true)
               || jsonb_build_object('quest_title', format('%s · Floor %s', v_d.name, v_r.floor + 1));
  end if;
  v_award := jsonb_set(v_award, '{events}', (v_award->'events') || v_events);
  return jsonb_build_object('cleared', v_boss, 'award', v_award, 'floor', v_r.floor + 1);
end $$;

-- ---------------------------------------------------------------- end-of-day recap
create function public.day_recap(p_day date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_day date := coalesce(p_day, public.pkt_today());
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  return jsonb_build_object(
    'day', v_day,
    'xp', (select coalesce(sum(amount), 0) from public.xp_logs where user_id = v_uid and day = v_day),
    'by_stat', coalesce((select jsonb_object_agg(stat_code, s) from (
        select stat_code, sum(amount) s from public.xp_logs where user_id = v_uid and day = v_day group by stat_code) x), '{}'::jsonb),
    'quests', coalesce((select jsonb_agg(title order by completed_at) from public.daily_quests
                        where user_id = v_uid and day = v_day and status = 'done'), '[]'::jsonb),
    'bosses', coalesce((select jsonb_agg(title) from public.tasks
                        where user_id = v_uid and is_boss and status = 'done'
                          and (done_at at time zone 'Asia/Karachi')::date = v_day), '[]'::jsonb),
    'tasks_done', (select count(*) from public.tasks where user_id = v_uid and status = 'done'
                     and (done_at at time zone 'Asia/Karachi')::date = v_day),
    'focus_min', (select coalesce(sum(planned_min), 0) from public.focus_sessions where user_id = v_uid and day = v_day and status = 'done'),
    'pages', (select coalesce(sum(pages), 0) from public.reading_logs where user_id = v_uid and day = v_day),
    'workouts', (select count(*) from public.workouts where user_id = v_uid and day = v_day),
    'prs', (select count(*) from public.workout_sets ws join public.workouts w on w.id = ws.workout_id
            where ws.user_id = v_uid and w.day = v_day and ws.is_pr),
    'floors', (select count(*) from public.xp_logs where user_id = v_uid and day = v_day and source_type in ('dungeon','dungeon_floor')),
    'streak', (select current from public.user_streaks where user_id = v_uid),
    'profile', (select jsonb_build_object('name', p.display_name, 'username', p.username, 'level', p.hunter_level,
                       'rank', p.overall_rank, 'class', c.name, 'title', t.name)
                from public.profiles p left join public.classes c on c.code = p.class_code
                left join public.titles t on t.code = p.equipped_title where p.id = v_uid)
  );
end $$;

-- ---------------------------------------------------------------- grants
revoke execute on all functions in schema private from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'open_chest(bigint)', 'save_avatar(jsonb)', 'equip_title(text)', 'my_rewards()', 'my_tasks()',
    'add_task(text, date)', 'postpone_task(bigint)', 'drop_task(bigint)', 'add_subtask(bigint, text)',
    'complete_subtask(bigint)', 'complete_task(bigint)', 'my_dungeons()', 'enter_dungeon(text)',
    'leave_dungeon(bigint)', 'clear_dungeon_floor(bigint)', 'day_recap(date)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
