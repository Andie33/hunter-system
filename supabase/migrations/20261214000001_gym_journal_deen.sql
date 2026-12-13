-- M4: STR gym tracker (exercises, programs, workouts, muscle ranks), WIS journal, private Deen.
--
-- Security notes
-- * Gym: workouts, sets, body weight and muscle ranks are written only by log_workout /
--   set_body_weight (they feed scoring). Clients read their own rows.
-- * Journal: owner-only RLS on every operation. Entries are created by submit_journal_entry
--   (so verification and XP happen once, server-side); the owner may edit/delete their own
--   entries. Scoring reads only journal_log (metadata: day, kind, verified), never content.
-- * Deen: owner-only RLS on every operation, written directly by the client. No function
--   that scores or ranks ever reads deen_* tables. Deen earns no XP.

-- ---------------------------------------------------------------- verified quest kinds
alter table public.quest_library drop constraint quest_library_verification_check;
alter table public.quest_library add constraint quest_library_verification_check
  check (verification in ('self','focus','reading','wakeup','workout','journal'));

-- ---------------------------------------------------------------- gym reference
create table public.muscles (
  code       text primary key,
  name       text not null,
  sort_order integer not null
);

create table public.exercises (
  code           text primary key,
  name           text not null,
  primary_muscle text not null references public.muscles(code),
  secondary      text[] not null default '{}',
  equipment      text not null check (equipment in ('barbell','dumbbell','machine','cable','bodyweight','kettlebell','band')),
  is_bodyweight  boolean not null default false,
  -- "intermediate" standard. Weighted: estimated 1-rep max / body weight. Bodyweight: reps in one set.
  std_ratio      numeric not null check (std_ratio > 0),
  sort_order     integer not null default 0
);

create table public.programs (
  code          text primary key,
  name          text not null,
  description   text not null,
  days_per_week integer not null,
  sort_order    integer not null default 0
);

create table public.program_days (
  program_code text not null references public.programs(code) on delete cascade,
  day_index    integer not null,
  name         text not null,
  primary key (program_code, day_index)
);

create table public.program_exercises (
  program_code  text not null,
  day_index     integer not null,
  sort_order    integer not null,
  exercise_code text not null references public.exercises(code),
  sets          integer not null,
  reps_low      integer not null,
  reps_high     integer not null,
  primary key (program_code, day_index, sort_order),
  foreign key (program_code, day_index) references public.program_days on delete cascade
);

do $$
declare t text;
begin
  foreach t in array array['muscles','exercises','programs','program_days','program_exercises'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "read" on public.%I for select to authenticated using (true)', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------- gym player data
create table public.user_programs (
  user_id        uuid primary key references public.profiles(id) on delete cascade,
  program_code   text not null references public.programs(code),
  next_day_index integer not null default 0,
  started_at     timestamptz not null default now()
);

create table public.workouts (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  day          date not null,
  program_code text references public.programs(code),
  day_index    integer,
  title        text not null,
  duration_min integer not null,
  total_sets   integer not null,
  volume_kg    numeric not null default 0,
  created_at   timestamptz not null default now()
);
create index workouts_user_day on public.workouts (user_id, day);

create table public.workout_sets (
  id            bigint generated always as identity primary key,
  workout_id    bigint not null references public.workouts(id) on delete cascade,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  exercise_code text not null references public.exercises(code),
  set_no        integer not null,
  reps          integer not null,
  weight_kg     numeric not null default 0,
  e1rm          numeric not null default 0,   -- estimated 1-rep max (weighted) or reps (bodyweight)
  is_pr         boolean not null default false,
  created_at    timestamptz not null default now()
);
create index workout_sets_user_ex on public.workout_sets (user_id, exercise_code, created_at desc);

-- Private body metrics (owner only). Written via set_body_weight.
create table public.body_metrics (
  user_id   uuid not null references public.profiles(id) on delete cascade,
  day       date not null,
  weight_kg numeric not null check (weight_kg between 25 and 300),
  primary key (user_id, day)
);

create table public.muscle_ranks (
  user_id      uuid not null references public.profiles(id) on delete cascade,
  muscle_code  text not null references public.muscles(code),
  rank         text not null default 'E',
  score        numeric not null default 0,
  last_trained date,
  sets_28d     integer not null default 0,
  updated_at   timestamptz not null default now(),
  primary key (user_id, muscle_code)
);

do $$
declare t text;
begin
  foreach t in array array['user_programs','workouts','workout_sets','body_metrics','muscle_ranks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "own rows" on public.%I for select to authenticated using (user_id = (select auth.uid()))', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------- journal (private)
create table public.journal_entries (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  day            date not null,
  kind           text not null check (kind in ('free','guided','weekly','decision')),
  title          text,
  body           text not null default '',
  answers        jsonb not null default '{}'::jsonb,
  word_count     integer not null default 0,
  typing_seconds integer not null default 0,
  verified       boolean not null default false,
  review_on      date,            -- decision journal: when to look back
  outcome        text,            -- decision journal: what actually happened
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index journal_entries_user on public.journal_entries (user_id, created_at desc);

alter table public.journal_entries enable row level security;
create policy "owner select" on public.journal_entries for select to authenticated using (user_id = (select auth.uid()));
create policy "owner update" on public.journal_entries for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "owner delete" on public.journal_entries for delete to authenticated using (user_id = (select auth.uid()));
revoke all on public.journal_entries from anon, authenticated;
grant select, delete on public.journal_entries to authenticated;
grant update (title, body, answers, outcome, updated_at) on public.journal_entries to authenticated;

-- Metadata only (no content): what scoring is allowed to see. Survives entry deletion.
create table public.journal_log (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  day        date not null,
  kind       text not null,
  verified   boolean not null,
  created_at timestamptz not null default now()
);
create index journal_log_user_day on public.journal_log (user_id, day);
alter table public.journal_log enable row level security;
create policy "own rows" on public.journal_log for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.journal_log from anon, authenticated;
grant select on public.journal_log to authenticated;

-- ---------------------------------------------------------------- Deen (private, no XP)
create table public.deen_settings (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  method     text not null default 'karachi',
  madhab     text not null default 'hanafi' check (madhab in ('hanafi','shafi')),
  latitude   numeric not null default 33.6844,
  longitude  numeric not null default 73.0479,
  place      text not null default 'Islamabad',
  updated_at timestamptz not null default now()
);
create table public.deen_salah (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  prayer  text not null check (prayer in ('fajr','dhuhr','asr','maghrib','isha')),
  status  text not null check (status in ('on_time','late','qaza','missed')),
  jamaat  boolean not null default false,
  primary key (user_id, day, prayer)
);
create table public.deen_quran (
  id      bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  pages   integer not null check (pages between 1 and 604),
  juz     integer check (juz between 1 and 30),
  note    text check (length(note) <= 200)
);
create table public.deen_hifz (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  surah      integer not null check (surah between 1 and 114),
  ayah_from  integer not null default 1 check (ayah_from >= 1),
  ayah_to    integer not null check (ayah_to >= 1),
  status     text not null default 'learning' check (status in ('learning','memorised','revising')),
  updated_at timestamptz not null default now()
);
create table public.deen_adhkar (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  morning boolean not null default false,
  evening boolean not null default false,
  primary key (user_id, day)
);
create table public.deen_tasbeeh (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  dhikr   text not null check (length(dhikr) between 1 and 60),
  count   integer not null default 0 check (count >= 0),
  primary key (user_id, day, dhikr)
);
create table public.deen_fasts (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null,
  kind    text not null check (kind in ('ramadan','sunnah','nafl','qaza')),
  primary key (user_id, day)
);
create table public.deen_good_deeds (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  day        date not null,
  note       text not null check (length(note) between 1 and 200),
  created_at timestamptz not null default now()
);

do $$
declare t text;
begin
  foreach t in array array['deen_settings','deen_salah','deen_quran','deen_hifz','deen_adhkar',
                           'deen_tasbeeh','deen_fasts','deen_good_deeds'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "owner only" on public.%I for all to authenticated
                    using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------- gym logic
create function private.rank_for_score(p_score numeric)
returns text language sql immutable set search_path = '' as $$
  select case when p_score < 0.35 then 'E' when p_score < 0.55 then 'D' when p_score < 0.75 then 'C'
              when p_score < 1.0 then 'B' when p_score < 1.3 then 'A' else 'S' end
$$;

-- Muscle rank = best strength vs the intermediate standard over the last 120 days
-- (1.0 = intermediate = B), minus one tier per 3 weeks without training after 2 weeks idle.
create function private.recompute_muscles(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_today date := public.pkt_today();
  v_bw numeric;
  v_m record;
  v_old text;
  v_new text;
  v_score numeric;
  v_last date;
  v_sets integer;
  v_order integer;
  v_events jsonb := '[]'::jsonb;
begin
  select weight_kg into v_bw from public.body_metrics where user_id = p_user order by day desc limit 1;
  v_bw := coalesce(v_bw, 70);
  for v_m in select code, name from public.muscles loop
    select coalesce(max(case when e.is_bodyweight then ws.e1rm / e.std_ratio
                             else ws.e1rm / v_bw / e.std_ratio end), 0)
      into v_score
    from public.workout_sets ws join public.exercises e on e.code = ws.exercise_code
    where ws.user_id = p_user and e.primary_muscle = v_m.code and ws.created_at > now() - interval '120 days';

    select max(w.day) into v_last
    from public.workout_sets ws join public.exercises e on e.code = ws.exercise_code
    join public.workouts w on w.id = ws.workout_id
    where ws.user_id = p_user and (e.primary_muscle = v_m.code or v_m.code = any (e.secondary));

    select count(*) into v_sets
    from public.workout_sets ws join public.exercises e on e.code = ws.exercise_code
    where ws.user_id = p_user and (e.primary_muscle = v_m.code or v_m.code = any (e.secondary))
      and ws.created_at > now() - interval '28 days';

    v_new := private.rank_for_score(v_score);
    if v_last is not null and v_today - v_last > 14 then
      v_order := greatest(1, private.rank_order(v_new) - ((v_today - v_last - 14) / 21));
      select rank into v_new from public.rank_thresholds where sort_order = v_order;
    end if;

    select rank into v_old from public.muscle_ranks where user_id = p_user and muscle_code = v_m.code;
    insert into public.muscle_ranks (user_id, muscle_code, rank, score, last_trained, sets_28d, updated_at)
    values (p_user, v_m.code, v_new, round(v_score, 3), v_last, v_sets, now())
    on conflict (user_id, muscle_code) do update
      set rank = excluded.rank, score = excluded.score, last_trained = excluded.last_trained,
          sets_28d = excluded.sets_28d, updated_at = now();
    if v_old is not null and v_old <> v_new and private.rank_order(v_new) > private.rank_order(v_old) then
      v_events := v_events || jsonb_build_object('type', 'muscle_rank', 'stat', v_m.name, 'from', v_old, 'to', v_new);
    end if;
  end loop;
  return v_events;
end $$;

-- ---------------------------------------------------------------- verified quests (replaces M3 version)
create or replace function private.sync_verified_quests(p_user uuid)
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
      when 'workout' then (select count(*) from public.workouts where user_id = p_user and day = v_day)
      when 'journal' then (select count(*) from public.journal_log
                           where user_id = p_user and day = v_day and verified)
      else 0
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

-- ---------------------------------------------------------------- gym RPCs
create function public.set_body_weight(p_kg numeric)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_kg not between 25 and 300 then raise exception 'weight must be 25-300 kg'; end if;
  insert into public.body_metrics (user_id, day, weight_kg) values (v_uid, public.pkt_today(), round(p_kg, 1))
  on conflict (user_id, day) do update set weight_kg = excluded.weight_kg;
  perform private.recompute_muscles(v_uid);
end $$;

create function public.choose_program(p_code text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_code is null then
    delete from public.user_programs where user_id = v_uid;
    return;
  end if;
  if not exists (select 1 from public.programs where code = p_code) then raise exception 'unknown program'; end if;
  insert into public.user_programs (user_id, program_code) values (v_uid, p_code)
  on conflict (user_id) do update set program_code = excluded.program_code, next_day_index = 0, started_at = now();
end $$;

-- p_sets: [{"exercise":"bench_press","reps":8,"weight":40}, ...]
create function public.log_workout(p_sets jsonb, p_duration_min integer, p_program_code text default null,
                                   p_day_index integer default null, p_title text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_n integer;
  v_wid bigint;
  v_s jsonb;
  v_i integer := 0;
  v_ex public.exercises;
  v_reps integer;
  v_w numeric;
  v_e1 numeric;
  v_prev numeric;
  v_prs jsonb := '[]'::jsonb;
  v_pr_seen text[] := '{}';
  v_volume numeric := 0;
  v_today_count integer;
  v_award jsonb := null;
  v_title text;
  v_muscles jsonb;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if jsonb_typeof(p_sets) <> 'array' then raise exception 'sets must be a list'; end if;
  v_n := jsonb_array_length(p_sets);
  if v_n not between 1 and 60 then raise exception 'log 1-60 sets'; end if;
  if p_duration_min not between 1 and 240 then raise exception 'duration must be 1-240 minutes'; end if;
  if p_program_code is not null and not exists (
      select 1 from public.program_days where program_code = p_program_code and day_index = p_day_index) then
    raise exception 'unknown program day';
  end if;

  v_title := coalesce(nullif(trim(p_title), ''),
                      (select name from public.program_days where program_code = p_program_code and day_index = p_day_index),
                      'Workout');
  insert into public.workouts (user_id, day, program_code, day_index, title, duration_min, total_sets)
  values (v_uid, v_today, p_program_code, p_day_index, left(v_title, 60), p_duration_min, v_n)
  returning id into v_wid;

  for v_s in select * from jsonb_array_elements(p_sets) loop
    v_i := v_i + 1;
    select * into v_ex from public.exercises where code = v_s->>'exercise';
    if not found then raise exception 'unknown exercise %', v_s->>'exercise'; end if;
    v_reps := (v_s->>'reps')::integer;
    v_w := coalesce((v_s->>'weight')::numeric, 0);
    if v_reps not between 1 and 100 then raise exception 'reps must be 1-100'; end if;
    if v_w not between 0 and 500 then raise exception 'weight must be 0-500 kg'; end if;
    -- Epley estimate, trusting at most 12 reps; bodyweight moves use reps (+ added weight as reps).
    v_e1 := case when v_ex.is_bodyweight then v_reps + v_w / 2.5
                 else round(v_w * (1 + least(v_reps, 12) / 30.0), 1) end;
    select max(e1rm) into v_prev from public.workout_sets where user_id = v_uid and exercise_code = v_ex.code;
    insert into public.workout_sets (workout_id, user_id, exercise_code, set_no, reps, weight_kg, e1rm, is_pr)
    values (v_wid, v_uid, v_ex.code, v_i, v_reps, v_w, v_e1, v_prev is not null and v_e1 > v_prev);
    if v_prev is not null and v_e1 > v_prev and not v_ex.code = any (v_pr_seen) then
      v_prs := v_prs || jsonb_build_object('exercise', v_ex.name, 'e1rm', v_e1, 'previous', v_prev);
      v_pr_seen := v_pr_seen || v_ex.code;
    end if;
    v_volume := v_volume + v_reps * v_w;
  end loop;
  update public.workouts set volume_kg = v_volume where id = v_wid;

  if p_program_code is not null then
    update public.user_programs
       set next_day_index = (p_day_index + 1) % greatest(1, (select count(*) from public.program_days where program_code = p_program_code))
     where user_id = v_uid and program_code = p_program_code;
  end if;

  -- XP: 20 + 6 per set (max 200), for up to 2 workouts a day. PRs add 25 each (max 3).
  select count(*) into v_today_count from public.workouts where user_id = v_uid and day = v_today;
  if v_today_count <= 2 then
    v_award := private.award_xp(v_uid, 'STR', least(200, 20 + 6 * v_n) + 25 * least(jsonb_array_length(v_prs), 3),
                                'workout', v_wid::text, v_title, true, true)
               || jsonb_build_object('quest_title', v_title);
  end if;
  v_muscles := private.recompute_muscles(v_uid);
  if v_award is not null then
    v_award := jsonb_set(v_award, '{events}', (v_award->'events') || v_muscles);
  end if;

  return jsonb_build_object('workout_id', v_wid, 'award', v_award, 'prs', v_prs, 'muscle_events', v_muscles,
                            'quests', private.sync_verified_quests(v_uid));
end $$;

-- Everything the Gym tab needs in one call (decay is applied on read).
create function public.my_gym()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform private.recompute_muscles(v_uid);
  return jsonb_build_object(
    'muscles', (select jsonb_agg(jsonb_build_object('code', m.code, 'name', m.name, 'rank', coalesce(r.rank, 'E'),
                       'score', coalesce(r.score, 0), 'last_trained', r.last_trained, 'sets_28d', coalesce(r.sets_28d, 0))
                       order by m.sort_order)
                from public.muscles m left join public.muscle_ranks r on r.muscle_code = m.code and r.user_id = v_uid),
    'body_weight', (select weight_kg from public.body_metrics where user_id = v_uid order by day desc limit 1),
    'program', (select jsonb_build_object('code', up.program_code, 'name', p.name, 'next_day_index', up.next_day_index,
                       'next_day_name', pd.name)
                from public.user_programs up join public.programs p on p.code = up.program_code
                left join public.program_days pd on pd.program_code = up.program_code and pd.day_index = up.next_day_index
                where up.user_id = v_uid),
    'recent', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'day', w.day, 'title', w.title,
                       'sets', w.total_sets, 'volume', w.volume_kg, 'minutes', w.duration_min) order by w.id desc)
                from (select * from public.workouts where user_id = v_uid order by id desc limit 10) w), '[]'::jsonb),
    'week_sets', (select count(*) from public.workout_sets ws join public.workouts w on w.id = ws.workout_id
                  where ws.user_id = v_uid and w.day > public.pkt_today() - 7),
    'workouts_today', (select count(*) from public.workouts where user_id = v_uid and day = public.pkt_today())
  );
end $$;

-- Last time this exercise was done, for progression suggestions.
create function public.exercise_last(p_code text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('reps', reps, 'weight', weight_kg) order by set_no), '[]'::jsonb)
  from public.workout_sets
  where user_id = auth.uid() and workout_id = (
    select workout_id from public.workout_sets where user_id = auth.uid() and exercise_code = p_code
    order by id desc limit 1) and exercise_code = p_code
$$;

-- ---------------------------------------------------------------- journal RPCs
create function private.word_count(p_text text)
returns integer language sql immutable set search_path = '' as $$
  select coalesce(array_length(regexp_split_to_array(nullif(trim(p_text), ''), '\s+'), 1), 0)
$$;

create function public.submit_journal_entry(p_kind text, p_body text, p_answers jsonb, p_typing_seconds integer,
                                            p_pasted_chars integer default 0, p_title text default null,
                                            p_review_on date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.pkt_today();
  v_words integer;
  v_len integer;
  v_answers_ok boolean := true;
  v_reason text := null;
  v_verified boolean;
  v_id bigint;
  v_award jsonb := null;
  v_base integer;
  v_key text;
  v_val text;
  v_all text := coalesce(p_body, '');
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_kind not in ('free','guided','weekly','decision') then raise exception 'unknown journal type'; end if;
  if p_answers is null or jsonb_typeof(p_answers) <> 'object' then p_answers := '{}'::jsonb; end if;
  if length(coalesce(p_body, '')) > 20000 or length(p_answers::text) > 20000 then raise exception 'entry too long'; end if;

  for v_key, v_val in select key, value from jsonb_each_text(p_answers) loop
    v_all := v_all || ' ' || coalesce(v_val, '');
    if private.word_count(v_val) < 3 then v_answers_ok := false; end if;
  end loop;
  v_words := private.word_count(v_all);
  v_len := length(trim(v_all));

  -- Verification: enough words, prompts answered, and real typing time (not a paste).
  if p_kind = 'free' and v_words < 50 then v_reason := 'Write at least 50 words to earn XP.';
  elsif p_kind in ('guided','weekly','decision') and (not v_answers_ok or (select count(*) from jsonb_object_keys(p_answers)) < 2) then
    v_reason := 'Answer every prompt (a few words each) to earn XP.';
  elsif p_kind in ('guided','weekly','decision') and v_words < 30 then v_reason := 'Write at least 30 words to earn XP.';
  elsif coalesce(p_typing_seconds, 0) < v_words * 0.5 then v_reason := 'Typed too fast to count. Write it yourself, slowly.';
  elsif coalesce(p_pasted_chars, 0) > v_len / 2 then v_reason := 'Pasted text does not count. Write it yourself.';
  end if;
  v_verified := v_reason is null;

  insert into public.journal_entries (user_id, day, kind, title, body, answers, word_count, typing_seconds,
                                      verified, review_on)
  values (v_uid, v_today, p_kind, left(nullif(trim(p_title), ''), 80), coalesce(p_body, ''), p_answers, v_words,
          greatest(0, coalesce(p_typing_seconds, 0)), v_verified, p_review_on)
  returning id into v_id;
  insert into public.journal_log (user_id, day, kind, verified) values (v_uid, v_today, p_kind, v_verified);

  if v_verified then
    if p_kind = 'weekly' then
      if (select count(*) from public.journal_log where user_id = v_uid and kind = 'weekly' and verified
            and date_trunc('week', day) = date_trunc('week', v_today::timestamp)) = 1 then
        v_base := 120;
      end if;
    elsif (select count(*) from public.journal_log where user_id = v_uid and day = v_today and verified
             and kind <> 'weekly') <= 2 then
      v_base := case p_kind when 'decision' then 80 else 60 end;
    end if;
    if v_base is not null then
      -- Reason is generic: journal content never enters xp_logs.
      v_award := private.award_xp(v_uid, 'WIS', v_base, 'journal', null, 'Journal entry', true, true)
                 || jsonb_build_object('quest_title', case p_kind when 'weekly' then 'Weekly review'
                                                       when 'decision' then 'Decision journal' else 'Journal entry' end);
    end if;
  end if;

  return jsonb_build_object('id', v_id, 'verified', v_verified, 'reason', v_reason, 'words', v_words,
                            'award', v_award, 'quests', private.sync_verified_quests(v_uid));
end $$;

create function public.delete_all_journal()
returns integer language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.journal_entries where user_id = auth.uid();
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create function public.delete_all_deen()
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  delete from public.deen_salah where user_id = v_uid;
  delete from public.deen_quran where user_id = v_uid;
  delete from public.deen_hifz where user_id = v_uid;
  delete from public.deen_adhkar where user_id = v_uid;
  delete from public.deen_tasbeeh where user_id = v_uid;
  delete from public.deen_fasts where user_id = v_uid;
  delete from public.deen_good_deeds where user_id = v_uid;
  delete from public.deen_settings where user_id = v_uid;
end $$;

-- ---------------------------------------------------------------- grants
revoke execute on all functions in schema private from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'set_body_weight(numeric)', 'choose_program(text)', 'log_workout(jsonb, integer, text, integer, text)',
    'my_gym()', 'exercise_last(text)',
    'submit_journal_entry(text, text, jsonb, integer, integer, text, date)', 'delete_all_journal()',
    'delete_all_deen()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
