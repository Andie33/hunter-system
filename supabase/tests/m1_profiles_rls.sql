-- Security test for M1. Runs inside a transaction and rolls back (leaves no data).
-- Run: tools/sb.sh file supabase/tests/m1_profiles_rls.sql   → returns 'ALL PASSED' or raises.
begin;
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data)
values ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.local','{"full_name":"Alice"}'),
       ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.local','{}');
update public.profiles set username = 'bob_test', age_range = '13-17',
  city_id = (select id from public.cities where name='Islamabad'),
  area_id = (select id from public.areas where name='F-7')
  where id = '00000000-0000-0000-0000-0000000000b2';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);

do $$
declare n int; ok boolean;
begin
  -- trigger created profile with Google name
  if (select display_name from public.profiles where id = auth.uid()) is distinct from 'Alice' then
    raise exception 'FAIL: profile not auto-created'; end if;
  -- can only see own row in profiles
  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'FAIL: sees % profile rows', n; end if;
  -- can edit personal columns
  update public.profiles set username = 'alice_test', display_name = 'Alice T' where id = auth.uid();
  -- cannot edit server columns
  ok := false;
  begin update public.profiles set hunter_level = 99 where id = auth.uid();
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FAIL: could write hunter_level'; end if;
  ok := false;
  begin update public.profiles set is_bot = true where id = auth.uid();
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FAIL: could write is_bot'; end if;
  -- cannot edit someone else
  update public.profiles set display_name = 'hacked' where id = '00000000-0000-0000-0000-0000000000b2';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: edited another profile'; end if;
  -- cannot insert or delete
  ok := false;
  begin delete from public.profiles where id = auth.uid();
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FAIL: could delete profile'; end if;
  -- public view shows others but hides minors' area
  select count(*) into n from public.public_profiles where username = 'bob_test' and area_id is null;
  if n <> 1 then raise exception 'FAIL: minor area exposed or bob missing'; end if;
  -- area must belong to city
  ok := false;
  begin update public.profiles set city_id = null, area_id = (select min(id) from public.areas) where id = auth.uid();
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: area without matching city accepted'; end if;
end $$;

reset role;
set local role anon;
do $$ declare ok boolean := false; begin
  begin perform 1 from public.public_profiles; exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FAIL: anon can read public_profiles'; end if;
  begin perform 1 from public.profiles; raise exception 'FAIL: anon can read profiles';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
select 'ALL PASSED' as result;
rollback;
