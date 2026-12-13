-- Reset test: reset_my_progress wipes the caller only, keeps account + preferences, xp_logs stays
-- append-only otherwise, bots can be recreated fresh. Rolls back.
begin;
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local');
update public.profiles set username = 'alice_t', city_id = 1, area_id = 19, age_range = '18-24'
 where id = '00000000-0000-0000-0000-0000000000a1';
create temp table t_before (n bigint);
insert into t_before select count(*) from public.xp_logs where user_id <> '00000000-0000-0000-0000-0000000000a1';
grant all on t_before to authenticated;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', true);
  perform public.my_today();
  perform public.send_friend_request('b0700000-0000-4000-8000-000000000001');
  perform public.create_party('Test Party');
  perform public.add_task('Something');
  perform public.my_league();
  insert into public.deen_salah (user_id, day, prayer, status) values (auth.uid(), public.pkt_today(), 'fajr', 'on_time');
  perform public.save_push_subscription('https://push.example.test/keep', 'k', 'a');

  ok := false; begin perform public.reset_my_progress('yes'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: reset without RESET'; end if;

  r := public.reset_my_progress('RESET');
  if (r->>'bots_reset')::boolean then raise exception 'FAIL: bots reset while another real player exists'; end if;
end $$;
reset role;
do $$
declare u uuid := '00000000-0000-0000-0000-0000000000a1';
begin
  if (select awakened_at from public.profiles where id = u) is not null
     or (select total_xp from public.profiles where id = u) <> 0
     or (select username::text from public.profiles where id = u) <> 'alice_t' then raise exception 'FAIL: profile not reset'; end if;
  if exists (select 1 from public.xp_logs where user_id = u) or exists (select 1 from public.user_stats where user_id = u)
     or exists (select 1 from public.daily_quests where user_id = u) or exists (select 1 from public.tasks where user_id = u)
     or exists (select 1 from public.friendships where u in (requester_id, addressee_id))
     or exists (select 1 from public.party_members where user_id = u) or exists (select 1 from public.league_members where user_id = u)
     or exists (select 1 from public.deen_salah where user_id = u) or exists (select 1 from public.awakening_results where user_id = u)
    then raise exception 'FAIL: data left behind'; end if;
  if not exists (select 1 from public.user_settings where user_id = u) or not exists (select 1 from public.push_subscriptions where user_id = u)
    then raise exception 'FAIL: preferences/devices lost'; end if;
  if (select count(*) from public.xp_logs where user_id <> u) <> (select n from t_before) then raise exception 'FAIL: other players XP touched'; end if;
  -- append-only still holds outside a reset
  begin
    delete from public.xp_logs where user_id = 'b0700000-0000-4000-8000-000000000001';
    raise exception 'FAIL: xp_logs delete allowed';
  exception when raise_exception then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
  -- bots restart fresh
  perform private.reset_bots();
  if (select count(*) from public.profiles where is_bot) <> 4 or (select count(*) from public.bot_profiles) <> 4 then raise exception 'FAIL: bots not recreated'; end if;
  if exists (select 1 from public.xp_logs x join public.profiles p on p.id = x.user_id where p.is_bot and x.source_type not in ('awakening','bot_seed'))
    then raise exception 'FAIL: bots kept old activity'; end if;
end $$;
-- a fresh start works: awaken again
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select public.complete_awakening('{"pushups":2,"workouts":2,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal 2', false);
select public.my_today() is not null;
reset role;
select 'ALL PASSED' as result;
rollback;
