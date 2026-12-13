-- M3 test: daily quests, verification, streak rules, security. Rolls back; leaves no data.
-- Run: tools/sb.sh file supabase/tests/m3_daily_loop.sql  → 'ALL PASSED' or an exception.
begin;
update public.app_settings set value = '0' where key = 'crit_chance';
update public.app_settings set value = '100000' where key = 'daily_xp_cap';
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local');

create temp table t_ctx (k text primary key, v text);
grant all on t_ctx to authenticated;

set local role authenticated;
-- Bob awakens and gets quests
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
select public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
select public.my_today();
insert into t_ctx select 'bob_quest', min(id)::text from public.daily_quests;

-- Alice
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb; t jsonb; n int; v_id bigint; ex text; v_fid bigint;
begin
  ok := false; begin perform public.my_today(); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: my_today before awakening'; end if;

  perform public.complete_awakening('{"pushups":3,"workouts":3,"cardio":0,"reading":2,"study":2,"sleep":1,"screen":1,"wake":1,"journal":0,"social":1,"money":0,"create":1}', 'goal', false);
  t := public.my_today();
  if jsonb_array_length(t->'quests') <> 5 then raise exception 'FAIL: expected 5 quests, got %', t->'quests'; end if;
  if (select count(*) from jsonb_array_elements(t->'quests') q where q->>'kind' = 'starter') <> 1 then raise exception 'FAIL: starter'; end if;
  if (select count(*) from jsonb_array_elements(t->'quests') q where q->>'kind' = 'side') <> 1 then raise exception 'FAIL: side'; end if;
  if jsonb_array_length(t->'focus_stats') <> 3 or not (t->'focus_stats' ? 'DIS') then raise exception 'FAIL: focus stats %', t->'focus_stats'; end if;
  if (t->'streak'->>'shields')::int <> 1 then raise exception 'FAIL: starting shield'; end if;
  -- my_today is idempotent within a day
  if jsonb_array_length(public.my_today()->'quests') <> 5 then raise exception 'FAIL: regenerated quests'; end if;

  -- no direct writes
  foreach ex in array array[
    $q$update public.daily_quests set status = 'done'$q$,
    $q$insert into public.daily_quests (user_id, day, library_code, kind, stat_code, title, subtitle, xp, verification) values (auth.uid(), current_date, 'dis_bed', 'daily', 'DIS', 'x', 'x', 300, 'self')$q$,
    $q$update public.user_streaks set current = 100$q$,
    $q$insert into public.focus_sessions (user_id, day, planned_min, started_at) values (auth.uid(), current_date, 120, now() - interval '3 hours')$q$,
    $q$update public.focus_sessions set started_at = now() - interval '3 hours'$q$,
    $q$insert into public.reading_logs (user_id, day, pages) values (auth.uid(), current_date, 50)$q$,
    $q$insert into public.wake_checkins (user_id, day) values (auth.uid(), current_date)$q$,
    $q$insert into public.rest_days (user_id, day, kind) values (auth.uid(), current_date, 'rest')$q$,
    $q$update public.user_settings set focus_stats = array['STR','STR','STR'], busy_until = current_date + 100$q$,
    $q$select private.evaluate_day(auth.uid(), current_date)$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;

  -- self quest completes once
  select (q->>'id')::bigint into v_id from jsonb_array_elements(t->'quests') q where q->>'verification' = 'self' limit 1;
  r := public.complete_quest(v_id);
  if (r->>'awarded')::int <= 0 then raise exception 'FAIL: quest award %', r; end if;
  ok := false; begin perform public.complete_quest(v_id); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: quest completed twice'; end if;
  -- someone else's quest
  ok := false; begin perform public.complete_quest((select v::bigint from t_ctx where k = 'bob_quest')); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: completed another player''s quest'; end if;
  select count(*) into n from public.daily_quests where user_id <> auth.uid();
  if n <> 0 then raise exception 'FAIL: sees other players quests'; end if;

  -- focus: cannot finish early
  r := public.start_focus(25, 'Maths');
  v_fid := (r->>'id')::bigint;
  ok := false; begin perform public.finish_focus(v_fid); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: finished focus early'; end if;
  insert into t_ctx values ('focus_id', v_fid::text);

  -- reading
  r := public.log_reading(10, 'Atomic Habits');
  if (r->'award'->>'base')::int <> 30 then raise exception 'FAIL: reading xp %', r; end if;
  ok := false; begin perform public.log_reading(0); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: 0 pages accepted'; end if;

  -- wake-up: set wake time to now (allowed preference), check in once
  update public.user_settings set wake_time = (now() at time zone 'Asia/Karachi')::time where user_id = auth.uid();
  r := public.check_in_wake();
  if (r->'award'->>'base')::int <> 60 then raise exception 'FAIL: wake %', r; end if;
  ok := false; begin perform public.check_in_wake(); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: double wake check-in'; end if;

  -- focus stats validation
  ok := false; begin perform public.set_focus_stats(array['STR','STR','INT']); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: duplicate focus stats'; end if;
  ok := false; begin perform public.set_focus_stats(array['STR','INT','BAL']); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: hidden stat as focus'; end if;
  perform public.set_focus_stats(array['STR','INT','WIS']);

  -- quit streaks
  v_id := public.add_quit_habit('Smoking');
  r := public.claim_quit_day(v_id);
  if (r->>'base')::int <> 20 then raise exception 'FAIL: quit claim %', r; end if;
  ok := false; begin perform public.claim_quit_day(v_id); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: quit claimed twice'; end if;

  -- busy mode limits
  ok := false; begin perform public.set_busy_mode(30); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: 30-day busy mode'; end if;
end $$;

reset role;

-- Focus finishes once the (backdated) time has passed, and verified quests sync.
update public.focus_sessions set started_at = now() - interval '26 minutes'
 where id = (select v::bigint from t_ctx where k = 'focus_id');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare r jsonb;
begin
  r := public.finish_focus((select v::bigint from t_ctx where k = 'focus_id'));
  if (r->'award'->>'base')::int <> 50 then raise exception 'FAIL: focus xp %', r; end if;
  if (public.my_today()->'focus'->>'minutes_today')::int <> 25 then raise exception 'FAIL: focus minutes'; end if;
end $$;
reset role;

-- Day evaluation rules (as the server).
do $$
declare
  a constant uuid := '00000000-0000-0000-0000-0000000000a1';
  d date := public.pkt_today();
  res text; s public.user_streaks;
begin
  -- cleared day: 3 done quests
  insert into public.daily_quests (user_id, day, library_code, kind, stat_code, title, subtitle, xp, verification, status)
  select a, d - 30, code, 'daily', stat_code, title, '', xp, 'self', 'done'
  from public.quest_library where code in ('dis_bed','wis_grateful','vit_water');
  update public.user_streaks set current = 6, shields = 1 where user_id = a;
  res := private.evaluate_day(a, d - 30);
  select * into s from public.user_streaks where user_id = a;
  if res <> 'cleared' or s.current <> 7 or s.shields <> 2 then raise exception 'FAIL: cleared/shield earn % %', res, s; end if;

  -- a missed day uses a shield
  res := private.evaluate_day(a, d - 29);
  select * into s from public.user_streaks where user_id = a;
  if res <> 'shielded' or s.current <> 7 or s.shields <> 1 then raise exception 'FAIL: shield use % %', res, s; end if;

  -- rest day is neutral
  insert into public.rest_days values (a, d - 28, 'rest');
  res := private.evaluate_day(a, d - 28);
  if res <> 'rest' then raise exception 'FAIL: rest %', res; end if;

  -- no shields left: 3 empty days in a row → streak reset + rank drop
  update public.user_streaks set shields = 0, missed_in_row = 0, zero_run = 0 where user_id = a;
  perform private.evaluate_day(a, d - 27);
  perform private.evaluate_day(a, d - 26);
  select * into s from public.user_streaks where user_id = a;
  if s.current <> 0 or s.missed_in_row <> 2 then raise exception 'FAIL: missed days %', s; end if;
  perform private.evaluate_day(a, d - 25);
  if (select count(*) from public.rank_drops where user_id = a) <> 1 then raise exception 'FAIL: rank drop'; end if;

  -- comeback after 3+ quiet days: today's quests include a comeback quest
  delete from public.daily_quests where user_id = a and day = d;
  update public.user_streaks set last_evaluated_day = d - 1, zero_run = 3 where user_id = a;
  perform private.ensure_day(a);
  if not exists (select 1 from public.daily_quests where user_id = a and day = d and kind = 'comeback') then
    raise exception 'FAIL: no comeback quest'; end if;

  -- penalty after yesterday was missed (but not a long absence)
  delete from public.daily_quests where user_id = a and day = d;
  insert into public.day_results values (a, d - 1, 'missed', 0, 3) on conflict (user_id, day) do update set result = 'missed';
  update public.user_streaks set last_evaluated_day = d - 1, zero_run = 1 where user_id = a;
  perform private.ensure_day(a);
  if not exists (select 1 from public.daily_quests where user_id = a and day = d and kind = 'penalty') then
    raise exception 'FAIL: no penalty quest'; end if;

  -- lazy evaluation fills the gap since the last visit
  delete from public.day_results where user_id = a and day >= d - 5;
  update public.user_streaks set last_evaluated_day = d - 6 where user_id = a;
  perform private.ensure_day(a);
  if (select count(*) from public.day_results where user_id = a and day between d - 5 and d - 1) <> 5 then
    raise exception 'FAIL: gap not evaluated'; end if;
end $$;

-- Rest day: once per week, clears open quests.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  perform public.take_rest_day();
  if exists (select 1 from public.daily_quests where day = public.pkt_today() and status = 'open') then
    raise exception 'FAIL: open quests remain on rest day'; end if;
  if public.my_today()->>'mode' <> 'rest' then raise exception 'FAIL: mode not rest'; end if;
  ok := false; begin perform public.take_rest_day(); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: two rest days in a week'; end if;
end $$;
reset role;

select 'ALL PASSED' as result;
rollback;
