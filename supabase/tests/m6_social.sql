-- M6 test: friends, bots auto-accept, feed visibility, reactions, party + vows, duels, rival,
-- notifications own-only, no direct writes. Rolls back.
begin;
update public.app_settings set value = '0' where key = 'crit_chance';
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local'),
  ('00000000-0000-0000-0000-0000000000c3','00000000-0000-0000-0000-000000000000','authenticated','authenticated','c@test.local');
update public.profiles set username = 'alice_t', display_name = 'Alice' where id = '00000000-0000-0000-0000-0000000000a1';
update public.profiles set username = 'bob_t', display_name = 'Bob' where id = '00000000-0000-0000-0000-0000000000b2';
update public.profiles set username = 'carol_t', display_name = 'Carol', age_range = '13-17', city_id = 1, area_id = 19 where id = '00000000-0000-0000-0000-0000000000c3';

create temp table t_ev (id bigint);
grant all on t_ev to authenticated;
set local role authenticated;
-- everyone awakens
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
select public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
select public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean; r jsonb; ex text; v_bot uuid := 'b0700000-0000-4000-8000-000000000001'; v_ev bigint;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);

  -- search finds bots and people; under-18 area hidden
  r := public.search_players('carol');
  if jsonb_array_length(r) <> 1 or r->0->>'area' is not null then raise exception 'FAIL: search/minor area %', r; end if;
  if jsonb_array_length(public.search_players('')) < 4 then raise exception 'FAIL: search empty'; end if;

  -- bots auto-accept; humans need to accept
  if public.send_friend_request(v_bot) <> 'accepted' then raise exception 'FAIL: bot accept'; end if;
  if public.send_friend_request('00000000-0000-0000-0000-0000000000b2') <> 'pending' then raise exception 'FAIL: pending'; end if;
  if jsonb_array_length(public.friends_board()->'board') <> 2 then raise exception 'FAIL: friends too early'; end if;

  -- compare / duel need friendship
  ok := false; begin perform public.compare_with('00000000-0000-0000-0000-0000000000c3'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: compare non-friend'; end if;
  ok := false; begin perform public.challenge_duel('00000000-0000-0000-0000-0000000000c3', 3); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: duel non-friend'; end if;
  perform public.compare_with(v_bot);

  -- duel with a bot is active immediately; second duel refused
  perform public.challenge_duel(v_bot, 3);
  if (public.my_duels()->0->>'status') <> 'active' then raise exception 'FAIL: bot duel not active'; end if;
  ok := false; begin perform public.challenge_duel(v_bot, 7); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: double duel'; end if;

  -- party: friends only, vows witnessed
  ok := false; begin perform public.make_vow('No sugar', 7); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: vow without party'; end if;
  perform public.create_party('Night Owls');
  perform public.add_party_member(v_bot);
  ok := false; begin perform public.add_party_member('00000000-0000-0000-0000-0000000000c3'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: added non-friend'; end if;
  perform public.make_vow('No sugar', 7);
  perform public.checkin_vow((public.my_party()->'vows'->0->>'id')::bigint);
  r := public.my_party();
  if jsonb_array_length(r->'members') <> 2 or (r->'vows'->0->>'done')::int <> 1 then raise exception 'FAIL: party %', r; end if;
  perform public.break_vow((r->'vows'->0->>'id')::bigint);

  -- rival assigned (prefers friends)
  r := public.my_rival();
  if r->'rival'->>'id' <> v_bot::text then raise exception 'FAIL: rival %', r; end if;

  -- no direct writes / reads of server tables
  foreach ex in array array[
    $q$insert into public.friendships (requester_id, addressee_id, status) values (auth.uid(), '00000000-0000-0000-0000-0000000000c3', 'accepted')$q$,
    $q$insert into public.feed_events (user_id, kind) values (auth.uid(), 'title')$q$,
    $q$update public.duels set winner_id = auth.uid()$q$,
    $q$insert into public.party_members (party_id, user_id) values (1, '00000000-0000-0000-0000-0000000000c3')$q$,
    $q$insert into public.notifications (user_id, kind, title) values (auth.uid(), 'x', 'x')$q$,
    $q$select * from public.feed_events$q$,
    $q$select * from public.friendships$q$,
    $q$select * from public.bot_profiles$q$,
    $q$update public.bot_profiles set mode = 'off'$q$
  ] loop
    ok := false;
    begin execute ex; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FAIL: allowed: %', ex; end if;
  end loop;
end $$;

-- a bot's event shows in Alice's feed; she can react; Bob (not a friend of the bot) can't
reset role;
insert into public.feed_events (user_id, kind, payload) values ('b0700000-0000-4000-8000-000000000001', 'title', '{"name":"Test"}');
insert into public.feed_events (user_id, kind, payload) values ('00000000-0000-0000-0000-0000000000c3', 'title', '{"name":"Hidden"}');
set local role authenticated;
do $$
declare r jsonb; v_ev bigint; ok boolean;
begin
  r := public.my_feed();
  if not exists (select 1 from jsonb_array_elements(r) e where e->'payload'->>'name' = 'Test') then raise exception 'FAIL: friend event missing'; end if;
  if exists (select 1 from jsonb_array_elements(r) e where e->'payload'->>'name' = 'Hidden') then raise exception 'FAIL: stranger event visible'; end if;
  if exists (select 1 from jsonb_array_elements(r) e where e->>'kind' in ('journal','deen')) then raise exception 'FAIL: private kinds in feed'; end if;
  v_ev := (select (e->>'id')::bigint from jsonb_array_elements(r) e where e->'payload'->>'name' = 'Test');
  perform public.react(v_ev, 'fire');
  if (select e->>'my_reaction' from jsonb_array_elements(public.my_feed()) e where (e->>'id')::bigint = v_ev) <> 'fire' then raise exception 'FAIL: reaction'; end if;
  insert into t_ev values (v_ev);
end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$
declare ok boolean; v_n int;
begin
  ok := false; begin perform public.react((select id from t_ev), 'clap'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: stranger reacted'; end if;
  -- Bob sees Alice's friend request, accepts; notifications are own-only
  if jsonb_array_length(public.friends_board()->'requests') <> 1 then raise exception 'FAIL: request missing'; end if;
  select count(*) into v_n from public.notifications;
  if v_n < 1 or exists (select 1 from public.notifications where user_id <> auth.uid()) then raise exception 'FAIL: notifications %', v_n; end if;
  perform public.respond_friend_request('00000000-0000-0000-0000-0000000000a1', true);
  if jsonb_array_length(public.friends_board()->'board') <> 2 then raise exception 'FAIL: board'; end if;
  perform public.mark_notifications_read();
  if exists (select 1 from public.notifications where read_at is null) then raise exception 'FAIL: mark read'; end if;
end $$;
reset role;
-- bots get no notifications; simulation runs without error
do $$ begin
  if exists (select 1 from public.notifications n join public.profiles p on p.id = n.user_id where p.is_bot) then raise exception 'FAIL: bot notified'; end if;
  perform private.simulate_bots();
end $$;
select 'ALL PASSED' as result;
rollback;
