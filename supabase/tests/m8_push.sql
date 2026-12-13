-- M8 test: push subscriptions are own-only and written via RPC; the push trigger never blocks
-- notifications; evening reminders run. Rolls back.
begin;
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local'),
  ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  perform public.complete_awakening('{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1}', 'goal', false);
  perform public.save_push_subscription('https://push.example.test/abc', 'key', 'auth');
  perform public.save_push_subscription('https://push.example.test/abc', 'key2', 'auth2');   -- upsert
  if (select count(*) from public.push_subscriptions) <> 1 then raise exception 'FAIL: own subscription'; end if;
  ok := false; begin perform public.save_push_subscription('http://insecure.test/x', 'k', 'a'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: non-https endpoint accepted'; end if;
  ok := false;
  begin insert into public.push_subscriptions (user_id, endpoint, p256dh, auth) values (auth.uid(), 'https://x.test/1', 'k', 'a');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FAIL: direct insert allowed'; end if;
end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$ begin
  if exists (select 1 from public.push_subscriptions) then raise exception 'FAIL: sees other subscriptions'; end if;
  delete from public.push_subscriptions;
end $$;
reset role;
do $$ begin
  if (select count(*) from public.push_subscriptions) <> 1 then raise exception 'FAIL: other user deleted a subscription'; end if;
  perform private.notify('00000000-0000-0000-0000-0000000000a1', 'test', 'Hello', 'World');   -- trigger must not fail
  if not exists (select 1 from public.notifications where title = 'Hello') then raise exception 'FAIL: notification lost'; end if;
  perform private.evening_reminders();
end $$;
select 'ALL PASSED' as result;
rollback;
