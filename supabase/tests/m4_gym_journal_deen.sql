-- M4 test: gym scoring, journal verification + privacy, Deen owner-only RLS. Rolls back.
-- Run: tools/sb.sh file supabase/tests/m4_gym_journal_deen.sql  → 'ALL PASSED' or an exception.
begin;
update public.app_settings set value = '0' where key = 'crit_chance';
update public.app_settings set value = '100000' where key = 'daily_xp_cap';
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local');

set local role authenticated;
-- Alice: gym + journal + deen
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb; g jsonb; ex text; v_id bigint;
begin
  perform public.complete_awakening('{"pushups":2,"workouts":2,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', true);
  perform public.my_today();
  perform public.set_body_weight(70);

  -- validation
  ok := false; begin perform public.log_workout('[]', 30); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: empty workout accepted'; end if;
  ok := false; begin perform public.log_workout('[{"exercise":"bench_press","reps":5,"weight":900}]', 30); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: 900 kg accepted'; end if;
  ok := false; begin perform public.log_workout('[{"exercise":"nope","reps":5,"weight":10}]', 30); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: unknown exercise accepted'; end if;

  -- first workout: XP, no PR
  r := public.log_workout('[{"exercise":"bench_press","reps":8,"weight":40},{"exercise":"bench_press","reps":8,"weight":40},{"exercise":"pushup","reps":20,"weight":0}]', 30);
  if (r->'award'->>'base')::int <> 38 then raise exception 'FAIL: workout base % ', r->'award'; end if;
  if jsonb_array_length(r->'prs') <> 0 then raise exception 'FAIL: PR on first workout'; end if;
  -- second workout: heavier bench = PR (+25), muscle rank rises
  r := public.log_workout('[{"exercise":"bench_press","reps":5,"weight":80}]', 20);
  if jsonb_array_length(r->'prs') <> 1 then raise exception 'FAIL: PR not detected %', r; end if;
  if (r->'award'->>'base')::int <> 51 then raise exception 'FAIL: PR bonus %', r->'award'; end if;
  g := public.my_gym();
  if (select m->>'rank' from jsonb_array_elements(g->'muscles') m where m->>'code' = 'chest') <> 'S' then
    raise exception 'FAIL: chest rank %', g->'muscles'; end if;   -- 80*(1+5/30)/70 = 1.33 → S
  -- third workout same day: no XP (2 a day)
  r := public.log_workout('[{"exercise":"plank","reps":10,"weight":0}]', 5);
  if r->'award' <> 'null'::jsonb then raise exception 'FAIL: third workout earned XP'; end if;

  -- gym tables are server-written only
  foreach ex in array array[
    $q$insert into public.workouts (user_id, day, title, duration_min, total_sets) values (auth.uid(), current_date, 'x', 1, 1)$q$,
    $q$update public.workout_sets set weight_kg = 500$q$,
    $q$update public.muscle_ranks set rank = 'S'$q$,
    $q$insert into public.body_metrics (user_id, day, weight_kg) values (auth.uid(), current_date - 1, 30)$q$,
    $q$insert into public.journal_entries (user_id, day, kind, body, verified) values (auth.uid(), current_date, 'free', 'x', true)$q$,
    $q$update public.journal_entries set verified = true$q$,
    $q$insert into public.journal_log (user_id, day, kind, verified) values (auth.uid(), current_date, 'free', true)$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;

  -- journal verification
  r := public.submit_journal_entry('free', 'too short entry', '{}', 60);
  if (r->>'verified')::boolean or r->'award' <> 'null'::jsonb then raise exception 'FAIL: short entry verified'; end if;
  r := public.submit_journal_entry('free', repeat('word ', 60), '{}', 5);
  if (r->>'verified')::boolean then raise exception 'FAIL: 60 words in 5s verified'; end if;
  r := public.submit_journal_entry('free', repeat('word ', 60), '{}', 120, 300);
  if (r->>'verified')::boolean then raise exception 'FAIL: pasted entry verified'; end if;
  r := public.submit_journal_entry('free', 'SECRET-CONTENT ' || repeat('word ', 60), '{}', 120);
  if not (r->>'verified')::boolean or (r->'award'->>'base')::int <> 60 then raise exception 'FAIL: good entry %', r; end if;
  r := public.submit_journal_entry('guided', '', '{"win":"finished my project today","lesson":"start earlier in the day","focus":"gym and reading tomorrow morning"}', 10);
  if (r->>'verified')::boolean then raise exception 'FAIL: guided under 30 words verified'; end if;
  if exists (select 1 from public.xp_logs where reason like '%SECRET%') then raise exception 'FAIL: journal content in xp_logs'; end if;
  -- owner can edit text but not verification
  select id into v_id from public.journal_entries limit 1;
  update public.journal_entries set body = 'edited', updated_at = now() where id = v_id;

  -- deen: owner writes directly
  insert into public.deen_salah (user_id, day, prayer, status, jamaat) values (auth.uid(), public.pkt_today(), 'fajr', 'on_time', true);
  insert into public.deen_good_deeds (user_id, day, note) values (auth.uid(), public.pkt_today(), 'helped a neighbour');
  ok := false;
  begin insert into public.deen_salah (user_id, day, prayer, status) values ('00000000-0000-0000-0000-0000000000b2', public.pkt_today(), 'fajr', 'on_time');
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: deen row written for another user'; end if;
end $$;

-- Bob sees none of it and cannot change it
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$
declare n int;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
  select (select count(*) from public.journal_entries) + (select count(*) from public.journal_log)
       + (select count(*) from public.deen_salah) + (select count(*) from public.deen_good_deeds)
       + (select count(*) from public.workouts) + (select count(*) from public.workout_sets)
       + (select count(*) from public.body_metrics) + (select count(*) from public.muscle_ranks) into n;
  if n <> 0 then raise exception 'FAIL: Bob sees % private rows', n; end if;
  update public.journal_entries set body = 'hacked';
  delete from public.journal_entries;
  delete from public.deen_salah;
  if public.delete_all_journal() <> 0 then raise exception 'FAIL: Bob deleted rows'; end if;
end $$;
reset role;
do $$
begin
  if exists (select 1 from public.journal_entries where body = 'hacked') then raise exception 'FAIL: Bob edited journal'; end if;
  if (select count(*) from public.deen_salah) <> 1 then raise exception 'FAIL: Bob deleted deen'; end if;
  if (select count(*) from public.journal_entries where body = 'edited') <> 1 then raise exception 'FAIL: owner edit'; end if;
end $$;

-- Alice deletes everything
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
begin
  if public.delete_all_journal() <> 5 then raise exception 'FAIL: delete_all_journal'; end if;
  perform public.delete_all_deen();
  if exists (select 1 from public.deen_salah) or exists (select 1 from public.deen_good_deeds) then
    raise exception 'FAIL: delete_all_deen'; end if;
end $$;
reset role;

select 'ALL PASSED' as result;
rollback;
