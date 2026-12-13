-- M7 test: leagues, ladders (minors excluded), area wars, raids, comparison, no direct writes. Rolls back.
begin;
update public.app_settings set value = '0' where key = 'crit_chance';
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000c3','00000000-0000-0000-0000-000000000000','authenticated','authenticated','c@test.local');
update public.profiles set username = 'alice_t', display_name = 'Alice', age_range = '18-24', city_id = 1, area_id = 19
 where id = '00000000-0000-0000-0000-0000000000a1';
update public.profiles set username = 'carol_t', display_name = 'Carol', age_range = '13-17', city_id = 1, area_id = 19
 where id = '00000000-0000-0000-0000-0000000000c3';
create temp table t_ctx (k text primary key, v text);
grant all on t_ctx to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
do $$
declare r jsonb;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
  r := public.my_ladder('area', 'week');
  if not coalesce((r->>'hidden')::boolean, false) then raise exception 'FAIL: minor sees area ladder'; end if;
  r := public.my_league();   -- minors still get a league
  if jsonb_array_length(r->'members') < 1 then raise exception 'FAIL: minor league'; end if;
end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb; ex text; v_raid bigint; v_bot uuid := 'b0700000-0000-4000-8000-000000000004';
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
  perform public.my_today();

  -- league seat
  r := public.my_league();
  if (r->>'tier')::int not between 1 and 6 or not exists (select 1 from jsonb_array_elements(r->'members') m where (m->>'me')::boolean)
    then raise exception 'FAIL: league %', r; end if;

  -- ladders: I'm on it, the minor is not
  r := public.my_ladder('area', 'all');
  if r->>'place' is null or (r->>'count')::int < 2 then raise exception 'FAIL: ladder %', r; end if;
  if exists (select 1 from jsonb_array_elements(r->'rows') x where x->>'username' = 'carol_t') then raise exception 'FAIL: minor on ladder'; end if;
  r := public.my_ladder('city', 'week');
  if r->>'scope_name' is null then raise exception 'FAIL: city ladder'; end if;
  ok := false; begin perform public.my_ladder('world', 'week'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: bad scope accepted'; end if;

  -- area war + comparison
  r := public.area_war();
  if not exists (select 1 from jsonb_array_elements(r->'standings') s where (s->>'mine')::boolean) then raise exception 'FAIL: war %', r; end if;
  r := public.my_comparison();
  if r->>'week' is null or r->>'area_name' is null then raise exception 'FAIL: comparison %', r; end if;

  -- raids: needs a friend; bot joins; leaving fails it for everyone
  v_raid := public.create_raid(25);
  ok := false; begin perform public.start_raid(v_raid); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: solo raid started'; end if;
  ok := false; begin perform public.invite_to_raid(v_bot); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: invited a non-friend'; end if;
  perform public.send_friend_request(v_bot);
  if public.invite_to_raid(v_bot) <> 'joined' then raise exception 'FAIL: bot did not join'; end if;
  r := public.start_raid(v_raid);
  if r->>'status' <> 'active' or jsonb_array_length(r->'members') <> 2 then raise exception 'FAIL: start %', r; end if;
  ok := false; begin perform public.finish_raid(v_raid); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: finished early'; end if;
  perform public.leave_raid(v_raid);
  if (public.my_raid()->>'status') <> 'failed' then raise exception 'FAIL: leave did not fail raid'; end if;
  if exists (select 1 from public.focus_sessions where status = 'active') then raise exception 'FAIL: sessions left running'; end if;

  v_raid := public.create_raid(25);
  perform public.invite_to_raid(v_bot);
  perform public.start_raid(v_raid);
  insert into t_ctx values ('raid', v_raid::text);

  -- no direct writes
  foreach ex in array array[
    $q$insert into public.league_members (week_start, user_id, season_id, tier, group_no) values (current_date, auth.uid(), 1, 6, 1)$q$,
    $q$update public.ladder_entries set place = 1$q$,
    $q$select * from public.ladder_entries$q$,
    $q$update public.raids set status = 'done'$q$,
    $q$insert into public.area_war_results (war_id, area_id, points, members, place) values (1, 19, 1, 1, 1)$q$,
    $q$update public.raid_members set last_seen = now()$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;
end $$;

-- time travel (as the server would see it): the raid timer ran out, Alice stayed till the end
reset role;
update public.raids set starts_at = now() - interval '26 minutes', ends_at = now() - interval '1 minute'
 where id = (select v::bigint from t_ctx where k = 'raid');
update public.focus_sessions set started_at = now() - interval '26 minutes' where status = 'active';
set local role authenticated;
do $$
declare r jsonb; v_raid bigint := (select v::bigint from t_ctx where k = 'raid');
begin
  perform public.raid_ping(v_raid);
  r := public.finish_raid(v_raid);
  if (r->'award'->>'base')::int <> 50 or (r->'loot'->>'base')::int <> 25 or r->>'chest' <> 'common' then raise exception 'FAIL: raid reward %', r; end if;
  if not exists (select 1 from public.chests where source = 'raid') then raise exception 'FAIL: raid chest'; end if;
end $$;
reset role;
do $$ begin
  if not exists (select 1 from public.chests where source = 'raid' and user_id = 'b0700000-0000-4000-8000-000000000004') then raise exception 'FAIL: bot chest'; end if;
end $$;

-- league close: last week's group with 5 players -> 1 up, 1 down
do $$
declare v_ws date := private.week_start() - 7; v_season smallint := (private.current_season()).id; i int; u uuid;
begin
  for i in 1..5 loop
    u := ('00000000-0000-0000-0000-0000000001' || lpad(i::text, 2, '0'))::uuid;
    insert into auth.users (id, instance_id, aud, role, email) values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'l' || i || '@test.local');
    insert into public.league_members (week_start, user_id, season_id, tier, group_no) values (v_ws, u, v_season, 3, 999);
    insert into public.xp_logs (user_id, stat_code, amount, base_amount, multiplier, is_crit, combo, was_capped, source_type, reason, day, created_at)
    values (u, 'STR', i * 100, i * 100, 1, false, 0, false, 'test', 'x', v_ws + 1, now() - interval '6 days');
  end loop;
  perform private.close_league_weeks();
  if (select result from public.league_members where week_start = v_ws and user_id = '00000000-0000-0000-0000-000000000105') <> 'up'
     or (select result from public.league_members where week_start = v_ws and user_id = '00000000-0000-0000-0000-000000000101') <> 'down'
     or (select result from public.league_members where week_start = v_ws and user_id = '00000000-0000-0000-0000-000000000103') <> 'stay'
    then raise exception 'FAIL: league close'; end if;
  if (private.ensure_league('00000000-0000-0000-0000-000000000105')).tier <> 4 then raise exception 'FAIL: promotion tier'; end if;
  if (private.ensure_league('00000000-0000-0000-0000-000000000101')).tier <> 2 then raise exception 'FAIL: demotion tier'; end if;

  -- area war of last month closes; winning adults get the title
  insert into public.area_wars (city_id, month) values (1, (date_trunc('month', public.pkt_today()) - interval '1 month')::date);
  insert into public.xp_logs (user_id, stat_code, amount, base_amount, multiplier, is_crit, combo, was_capped, source_type, reason, day, created_at)
  values ('00000000-0000-0000-0000-0000000000a1', 'STR', 99999, 99999, 1, false, 0, false, 'test', 'x',
          (date_trunc('month', public.pkt_today()) - interval '1 month')::date + 3, now() - interval '20 days');
  perform private.close_area_wars();
  if (select winner_area_id from public.area_wars where month < date_trunc('month', public.pkt_today())::date and city_id = 1) <> 19
    then raise exception 'FAIL: war winner'; end if;
  if not exists (select 1 from public.user_titles where user_id = '00000000-0000-0000-0000-0000000000a1' and title_code = 'area_champion')
    then raise exception 'FAIL: champion title'; end if;
  perform private.refresh_ladders();
  perform private.simulate_bots();
end $$;
select 'ALL PASSED' as result;
rollback;
