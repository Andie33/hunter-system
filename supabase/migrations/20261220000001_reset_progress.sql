-- "Start over": wipe a player's progress and (for the solo prototype) restart the 4 bots.
--
-- reset_my_progress('RESET') deletes every row tied to the caller in tables that reference profiles
-- (stats, XP history, quests, gym, journal, Deen, rewards, social, competition), except their
-- preferences (user_settings) and push devices, then sets the profile back to "not awakened".
-- Sign-in, username, area and signup number stay. If the caller is the only real player, the bots
-- are deleted and recreated fresh. xp_logs stays append-only except inside this reset.

-- Append-only guard: also allow deletes for the one player being reset in this transaction.
create or replace function private.xp_logs_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    raise exception 'xp_logs is append-only';
  end if;
  if exists (select 1 from public.profiles p where p.id = old.user_id)
     and coalesce(current_setting('hunter.reset_user', true), '') <> old.user_id::text then
    raise exception 'xp_logs is append-only';
  end if;
  return old;
end $$;

create function private.wipe_player(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform set_config('hunter.reset_user', p_user::text, true);
  for r in
    select c.conrelid::regclass::text as tbl, a.attname as col
    from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
    where c.contype = 'f' and c.confrelid = 'public.profiles'::regclass and c.confdeltype = 'c'
      and c.conrelid::regclass::text not in ('public.user_settings', 'public.push_subscriptions', 'public.bot_profiles')
  loop
    execute format('delete from %s where %I = $1', r.tbl, r.col) using p_user;
  end loop;
  perform set_config('hunter.reset_user', '', true);
  update public.profiles
     set hunter_level = 1, total_xp = 0, overall_rank = 'E', class_code = null, awakened_at = null,
         main_goal = null, equipped_title = null, last_active_at = now()
   where id = p_user;
end $$;

create function private.create_bots()
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_bots jsonb := '[
    {"id":"b0700000-0000-4000-8000-000000000001","username":"iron_hamza","name":"Hamza R.","gender":"male","age":"25-34","area":"F-10","p":"gym",
     "answers":{"pushups":3,"workouts":3,"cardio":2,"reading":1,"study":1,"sleep":2,"screen":1,"wake":2,"journal":0,"social":2,"money":1,"create":0},
     "goal":"Get strong and stay consistent","program":"ppl","streak":12,
     "avatar":{"skin":"skin_3","hair":"hair_buzz","hair_color":"hc_black","beard":"beard_full","outfit":"out_tank","outfit_color":"oc_black","headwear":"hw_none","background":"bg_city"},
     "boost":{"STR":4200,"VIT":1600,"DIS":1100,"AGI":600}},
    {"id":"b0700000-0000-4000-8000-000000000002","username":"ayesha_reads","name":"Ayesha K.","gender":"female","age":"18-24","area":"G-9","p":"study",
     "answers":{"pushups":0,"workouts":1,"cardio":1,"reading":3,"study":3,"sleep":2,"screen":2,"wake":2,"journal":3,"social":1,"money":1,"create":2},
     "goal":"Top my semester","program":null,"streak":20,
     "avatar":{"skin":"skin_2","hair":"hair_long","hair_color":"hc_brown","beard":"beard_none","outfit":"out_abaya","outfit_color":"oc_teal","headwear":"hw_hijab","background":"bg_hills"},
     "boost":{"INT":4000,"WIS":2200,"DIS":1300,"CRF":700}},
    {"id":"b0700000-0000-4000-8000-000000000003","username":"bilal_onoff","name":"Bilal","gender":"male","age":"18-24","area":"I-8","p":"flaky",
     "answers":{"pushups":1,"workouts":1,"cardio":1,"reading":1,"study":1,"sleep":0,"screen":0,"wake":0,"journal":0,"social":2,"money":0,"create":2},
     "goal":"Stop wasting time on my phone","program":null,"streak":2,
     "avatar":{"skin":"skin_4","hair":"hair_curly","hair_color":"hc_black","beard":"beard_stubble","outfit":"out_hoodie","outfit_color":"oc_olive","headwear":"hw_cap","background":"bg_night"},
     "boost":{"CHA":900,"CRF":800,"AGI":400}},
    {"id":"b0700000-0000-4000-8000-000000000004","username":"zara_rival","name":"Zara M.","gender":"female","age":"25-34","area":"H-12","p":"rival",
     "answers":{"pushups":2,"workouts":2,"cardio":2,"reading":2,"study":2,"sleep":1,"screen":1,"wake":1,"journal":1,"social":1,"money":1,"create":1},
     "goal":"Beat my own records","program":"full_body","streak":5,
     "avatar":{"skin":"skin_1","hair":"hair_bun","hair_color":"hc_auburn","beard":"beard_none","outfit":"out_track","outfit_color":"oc_maroon","headwear":"hw_none","background":"bg_night"},
     "boost":{}}
  ]';
  b jsonb;
  v_id uuid;
  v_owner_xp bigint;
  s record;
  v_city smallint;
  v_claims text := current_setting('request.jwt.claims', true);
begin
  select id into v_city from public.cities limit 1;
  for b in select * from jsonb_array_elements(v_bots) loop
    v_id := (b->>'id')::uuid;
    if exists (select 1 from public.profiles where id = v_id) then continue; end if;
    insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data, raw_user_meta_data,
                            banned_until, created_at, updated_at, is_sso_user)
    values (v_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            (b->>'username') || '@bots.invalid', '{"provider":"bot","providers":[]}',
            jsonb_build_object('full_name', b->>'name'), 'infinity', now(), now(), false);
    update public.profiles
       set is_bot = true, username = b->>'username', display_name = b->>'name', gender = b->>'gender',
           age_range = b->>'age', city_id = v_city,
           area_id = (select id from public.areas where name = b->>'area')
     where id = v_id;
    perform private.bot_as(v_id);
    perform public.complete_awakening(b->'answers', b->>'goal', false);
    perform public.my_today();
    if b->>'program' is not null then perform public.choose_program(b->>'program'); end if;
    insert into public.avatars (user_id, config) values (v_id, b->'avatar');
    insert into public.bot_profiles (user_id, personality) values (v_id, b->>'p');
    -- an established history so the boards look alive
    for s in select key, value::int as v from jsonb_each_text(b->'boost') loop
      perform private.award_xp(v_id, s.key, s.v, 'bot_seed', null, 'Starting history', false, false);
    end loop;
    if b->>'p' = 'rival' then
      select max(total_xp) into v_owner_xp from public.profiles where not is_bot and awakened_at is not null;
      v_owner_xp := (coalesce(v_owner_xp, 0) - (select total_xp from public.profiles where id = v_id)) / 6;
      if v_owner_xp > 0 then
        for s in select code as key, 0 as v from (values ('STR'), ('INT'), ('DIS'), ('AGI'), ('VIT'), ('CHA')) x(code) loop
          perform private.award_xp(v_id, s.key, v_owner_xp::int, 'bot_seed', null, 'Starting history', false, false);
        end loop;
      end if;
    end if;
    update public.user_streaks set current = (b->>'streak')::int, best = greatest(best, (b->>'streak')::int) where user_id = v_id;
  end loop;
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);   -- restore the caller
  -- seeding is not news
  delete from public.feed_events where user_id in (select user_id from public.bot_profiles);
end $$;


create function private.reset_bots()
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- deleting the auth rows cascades to everything the bots did (xp_logs allows it once the profile is gone)
  delete from auth.users where id in (select id from public.profiles where is_bot);
  perform private.create_bots();
end $$;

create function public.reset_my_progress(p_confirm text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_bots boolean;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_confirm is distinct from 'RESET' then raise exception 'type RESET to confirm'; end if;
  if (select is_bot from public.profiles where id = v_uid) then raise exception 'not for bots'; end if;
  perform private.wipe_player(v_uid);
  -- solo prototype: when nobody else is playing, the bots start over too
  v_bots := not exists (select 1 from public.profiles where not is_bot and id <> v_uid and awakened_at is not null);
  if v_bots then perform private.reset_bots(); end if;
  perform private.refresh_ladders();
  return jsonb_build_object('bots_reset', v_bots);
end $$;

revoke execute on all functions in schema private from public, anon, authenticated;
revoke execute on function public.reset_my_progress(text) from public, anon;
grant execute on function public.reset_my_progress(text) to authenticated;
