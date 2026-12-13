-- M5 test: boss, dungeons, titles + multiplier, chests, avatar validation, recap. Rolls back.
begin;
update public.app_settings set value = '0' where key = 'crit_chance';
update public.app_settings set value = '100000' where key = 'daily_xp_cap';
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local');
create temp table t_ctx (k text primary key, v text);
grant all on t_ctx to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb; v_id bigint; v_run bigint; ex text; v_chest bigint; i int;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
  perform public.my_today();

  -- launch titles granted (signup_number is small in this project)
  r := public.my_rewards();
  if not exists (select 1 from public.user_titles where title_code = 'founding_hunter') then raise exception 'FAIL: launch title'; end if;
  if not exists (select 1 from public.inventory where cosmetic_code = 'frame_founder') then raise exception 'FAIL: founder frame'; end if;

  -- titles: only earned ones equip; multiplier applies
  ok := false; begin perform public.equip_title('iron_will'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: equipped unearned title'; end if;
  perform public.equip_title('founding_hunter');
  reset role;
  r := private.award_xp('00000000-0000-0000-0000-0000000000a1', 'INT', 100, 'test', null, 'x', false, true);
  set local role authenticated;
  if (r->>'awarded')::int <> 102 then raise exception 'FAIL: title multiplier %', r->>'awarded'; end if;
  perform public.equip_title(null);

  -- task → boss after 3 postpones; steps damage; final blow defeats
  v_id := public.add_task('Write the report');
  perform public.complete_task(v_id);   -- normal task: +25 DIS
  v_id := public.add_task('Clean the garage');
  perform public.postpone_task(v_id); perform public.postpone_task(v_id);
  if (select is_boss from public.tasks where id = v_id) then raise exception 'FAIL: boss too early'; end if;
  perform public.postpone_task(v_id);
  if not (select is_boss from public.tasks where id = v_id) then raise exception 'FAIL: not a boss'; end if;
  perform public.add_subtask(v_id, 'Empty one shelf');
  r := public.complete_subtask((select id from public.task_subtasks where task_id = v_id));
  if (r->>'damage')::int <> 50 or (r->>'hp')::int <> 50 then raise exception 'FAIL: damage %', r; end if;
  r := public.complete_task(v_id);
  if not (r->>'boss')::boolean or (r->'award'->>'base')::int <> 150 then raise exception 'FAIL: boss reward %', r; end if;
  if not exists (select 1 from public.chests where source = 'boss' and rarity = 'epic') then raise exception 'FAIL: boss chest'; end if;
  if not exists (select 1 from public.user_titles where title_code = 'delay_slayer') then raise exception 'FAIL: boss title'; end if;

  -- boss growth + overdue postpones (simulate the passage of days as the server would)
  reset role;
  v_id := (select max(id) from public.tasks) + 0;
  insert into public.tasks (user_id, title, due_day) values ('00000000-0000-0000-0000-0000000000a1', 'Old task', public.pkt_today() - 4) returning id into v_id;
  perform private.tick_tasks('00000000-0000-0000-0000-0000000000a1');
  if not (select is_boss from public.tasks where id = v_id) then raise exception 'FAIL: overdue task not boss'; end if;
  update public.tasks set boss_grown_day = public.pkt_today() - 2 where id = v_id;
  perform private.tick_tasks('00000000-0000-0000-0000-0000000000a1');
  if (select boss_max_hp from public.tasks where id = v_id) <> 130 then raise exception 'FAIL: boss growth'; end if;
  set local role authenticated;

  -- dungeons: one floor a day, fail on a missed day, clear at the end
  perform public.enter_dungeon('phone_free');
  ok := false; begin perform public.enter_dungeon('phone_free'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: entered twice'; end if;
  ok := false; begin perform public.enter_dungeon('coding_30'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: rank-locked dungeon entered'; end if;
  select id into v_run from public.dungeon_runs where dungeon_code = 'phone_free';
  r := public.clear_dungeon_floor(v_run);
  ok := false; begin perform public.clear_dungeon_floor(v_run); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: two floors in a day'; end if;
  reset role;
  update public.dungeon_runs set floor = 4, last_clear_day = public.pkt_today() - 1 where id = v_run;
  set local role authenticated;
  r := public.clear_dungeon_floor(v_run);
  if not (r->>'cleared')::boolean or (r->'award'->>'base')::int <> 250 then raise exception 'FAIL: dungeon clear %', r; end if;
  if not exists (select 1 from public.user_titles where title_code = 'unplugged') then raise exception 'FAIL: dungeon title'; end if;
  perform public.enter_dungeon('no_sugar');
  reset role;
  update public.dungeon_runs set started_day = public.pkt_today() - 3, last_clear_day = public.pkt_today() - 2
   where dungeon_code = 'no_sugar';
  set local role authenticated;
  perform public.my_dungeons();
  if (select status from public.dungeon_runs where dungeon_code = 'no_sugar') <> 'failed' then raise exception 'FAIL: missed day not failed'; end if;

  -- chests: open once, gives an owned cosmetic
  select id into v_chest from public.chests where source = 'boss';
  r := public.open_chest(v_chest);
  if r->>'type' <> 'cosmetic' or not exists (select 1 from public.inventory where cosmetic_code = r->>'code') then
    raise exception 'FAIL: chest reward %', r; end if;
  ok := false; begin perform public.open_chest(v_chest); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: chest opened twice'; end if;

  -- avatar: basic ok, unowned / rank-locked refused
  perform public.save_avatar('{"skin":"skin_3","hair":"hair_short","outfit":"out_kurta","headwear":"hw_topi","frame":"frame_founder"}');
  ok := false; begin perform public.save_avatar('{"outfit":"out_armor"}'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: unowned/locked item saved'; end if;
  ok := false; begin perform public.save_avatar('{"hair":"out_kurta"}'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: wrong slot saved'; end if;

  -- no direct writes
  foreach ex in array array[
    $q$insert into public.chests (user_id, rarity, source, source_id) values (auth.uid(), 'epic', 'x', 'y')$q$,
    $q$insert into public.inventory (user_id, cosmetic_code, source) values (auth.uid(), 'out_armor', 'x')$q$,
    $q$insert into public.user_titles (user_id, title_code) values (auth.uid(), 'iron_will')$q$,
    $q$update public.profiles set equipped_title = 'iron_will'$q$,
    $q$update public.tasks set boss_hp = 0$q$,
    $q$update public.dungeon_runs set floor = 99$q$,
    $q$insert into public.avatars (user_id, config) values (auth.uid(), '{}')$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;

  r := public.day_recap();
  if jsonb_array_length(r->'bosses') <> 1 or (r->>'xp')::int <= 0 then raise exception 'FAIL: recap %', r; end if;
end $$;

-- Bob can't touch Alice's things
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  if exists (select 1 from public.tasks) or exists (select 1 from public.chests) or exists (select 1 from public.inventory)
     or exists (select 1 from public.dungeon_runs) then raise exception 'FAIL: Bob sees Alice rows'; end if;
  ok := false;
  begin perform public.open_chest((select max(id) from public.chests)); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: Bob opened a chest'; end if;
end $$;
reset role;
select 'ALL PASSED' as result;
rollback;
