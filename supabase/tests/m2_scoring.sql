-- Security + behaviour test for the M2 scoring engine. Rolls back; leaves no data.
-- Run: tools/sb.sh file supabase/tests/m2_scoring.sql   → 'ALL PASSED' or an exception.
begin;
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local','{"full_name":"Alice"}'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local','{}');
-- Bob gets some XP through the engine (as the server would).
select private.award_xp('00000000-0000-0000-0000-0000000000b2', 'STR', 100, 'test', null, 'seed', false, false);
insert into public.user_settings (user_id) values ('00000000-0000-0000-0000-0000000000b2');
-- deterministic: no random critical hits during the test
update public.app_settings set value = '0' where key = 'crit_chance';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);

do $$
declare
  ok boolean; n int; r jsonb; d jsonb;
  good constant jsonb := '{"pushups":3,"workouts":2,"cardio":0,"reading":1,"study":2,"sleep":2,
                           "screen":1,"wake":1,"journal":0,"social":1,"money":0,"create":3}';
  ex text;
begin
  -- dashboard works before awakening
  d := public.my_dashboard();
  if (d->'profile'->>'awakened')::boolean then raise exception 'FAIL: awakened too early'; end if;

  -- tutorial blocked before awakening
  ok := false; begin perform public.complete_tutorial('water'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: tutorial allowed before awakening'; end if;

  -- no direct writes to scoring tables
  foreach ex in array array[
    $q$insert into public.user_stats (user_id, stat_code, xp) values (auth.uid(), 'STR', 99999)$q$,
    $q$update public.user_stats set xp = 99999$q$,
    $q$insert into public.xp_logs (user_id, stat_code, amount, base_amount, source_type, day) values (auth.uid(),'STR',1,1,'x',current_date)$q$,
    $q$update public.daily_progress set xp_earned = 0$q$,
    $q$delete from public.xp_logs$q$,
    $q$select private.award_xp(auth.uid(), 'STR', 500, 'hack', null, null, false, false)$q$,
    $q$update public.profiles set total_xp = 1, hunter_level = 99, class_code = 'sage', awakened_at = now() where id = auth.uid()$q$,
    $q$insert into public.awakening_results (user_id, answers) values (auth.uid(), '{}')$q$,
    $q$insert into public.tutorial_completions (user_id, quest_code) values (auth.uid(), 'water')$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;

  -- awakening input validation
  ok := false; begin perform public.complete_awakening('{"pushups":3}', 'goal', false); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: incomplete answers accepted'; end if;
  ok := false; begin perform public.complete_awakening(good || '{"pushups":7}', 'goal', false); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: out-of-range answer accepted'; end if;
  ok := false; begin perform public.complete_awakening(good || '{"extra":1}', 'goal', false); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: extra key accepted'; end if;
  ok := false; begin perform public.complete_awakening(good, '  ', false); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: empty goal accepted'; end if;

  -- valid awakening
  r := public.complete_awakening(good, 'Get fit and stop doomscrolling', true);
  select count(*) into n from public.user_stats where user_id = auth.uid();
  if n <> 9 then raise exception 'FAIL: expected 9 stats, got %', n; end if;
  -- STR answers 3,2 → avg 2.5 → C ; CRF 3 → C ; WIS 0 → E ; INT 1,2 → 1.5 → D
  if (select rank from public.user_stats where user_id = auth.uid() and stat_code = 'STR') <> 'C' then raise exception 'FAIL: STR rank'; end if;
  if (select rank from public.user_stats where user_id = auth.uid() and stat_code = 'INT') <> 'D' then raise exception 'FAIL: INT rank'; end if;
  if (select rank from public.user_stats where user_id = auth.uid() and stat_code = 'WIS') <> 'E' then raise exception 'FAIL: WIS rank'; end if;
  if r->>'class' <> 'battlemage' and r->>'class' <> 'forgemaster' then raise exception 'FAIL: class %', r->>'class'; end if;
  if (select deen_enabled from public.user_settings where user_id = auth.uid()) is not true then raise exception 'FAIL: deen setting'; end if;
  -- awakening XP is not counted against the daily cap
  if (public.my_dashboard()->'today'->>'xp')::int <> 0 then raise exception 'FAIL: awakening counted in cap'; end if;

  ok := false; begin perform public.complete_awakening(good, 'again', false); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: awakened twice'; end if;

  -- tutorial quests: XP, combo, once only
  r := public.complete_tutorial('water');
  if (r->>'awarded')::int < 100 then raise exception 'FAIL: tutorial XP %', r; end if;
  ok := false; begin perform public.complete_tutorial('water'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: tutorial completed twice'; end if;
  r := public.complete_tutorial('pushups');
  if (r->>'combo')::int <> 2 then raise exception 'FAIL: combo not counted %', r; end if;
  ok := false; begin perform public.complete_tutorial('nope'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: unknown quest accepted'; end if;

  -- privacy between players
  select count(*) into n from public.user_stats where user_id <> auth.uid();
  if n <> 0 then raise exception 'FAIL: sees other players stats'; end if;
  select count(*) into n from public.xp_logs where user_id <> auth.uid();
  if n <> 0 then raise exception 'FAIL: sees other players xp logs'; end if;
  select count(*) into n from public.user_settings;
  if n <> 1 then raise exception 'FAIL: sees other players settings'; end if;
  update public.user_settings set sfx_on = false where user_id = '00000000-0000-0000-0000-0000000000b2';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: edited other players settings'; end if;
  update public.user_settings set sfx_on = false where user_id = auth.uid();

  d := public.my_dashboard();
  if jsonb_array_length(d->'stats') <> 9 or (d->'profile'->>'awakened')::boolean is not true
     or jsonb_array_length(d->'tutorial') <> 5 then raise exception 'FAIL: dashboard %', d; end if;
end $$;

reset role;

-- server-side checks (as the database owner)
do $$
declare ok boolean; r jsonb;
begin
  -- xp_logs is append-only even for the owner role
  ok := false; begin update public.xp_logs set amount = 1; exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: xp_logs updatable'; end if;
  ok := false; begin delete from public.xp_logs; exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: xp_logs deletable'; end if;

  -- daily cap
  -- Alice has 100 + 110 (combo) = 210 capped XP today from tutorials
  if (select xp_earned from public.daily_progress where user_id = '00000000-0000-0000-0000-0000000000a1') <> 210 then
    raise exception 'FAIL: daily xp before cap test'; end if;
  update public.app_settings set value = '400' where key = 'daily_xp_cap';
  r := private.award_xp('00000000-0000-0000-0000-0000000000a1', 'INT', 500, 'test', null, null, false, true);
  if (r->>'capped')::boolean is not true or (r->>'awarded')::int <> 190 or (r->>'daily_xp')::int <> 400 then
    raise exception 'FAIL: cap %', r; end if;
  r := private.award_xp('00000000-0000-0000-0000-0000000000a1', 'INT', 50, 'test', null, null, false, true);
  if (r->>'awarded')::int <> 0 then raise exception 'FAIL: cap exceeded %', r; end if;

  -- deleting an account removes its logs (cascade passes the append-only guard)
  delete from auth.users where id = '00000000-0000-0000-0000-0000000000b2';
  if exists (select 1 from public.xp_logs where user_id = '00000000-0000-0000-0000-0000000000b2') then
    raise exception 'FAIL: logs survived account deletion'; end if;
end $$;

select 'ALL PASSED' as result;
rollback;
