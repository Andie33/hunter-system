-- Ladder snapshot also refreshes when the reader is not on it yet (new player, changed area).
create or replace function private.ladder_stale(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select max(refreshed_at) from public.ladder_entries), 'epoch') < now() - interval '1 minute'
      or not exists (select 1 from public.ladder_entries where user_id = p_user)
$$;
revoke execute on function private.ladder_stale(uuid) from public, anon, authenticated;

create or replace function public.my_ladder(p_scope text, p_period text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_id smallint;
  v_me public.ladder_entries;
  v_n integer;
  v_above public.ladder_entries;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_scope not in ('area','city') or p_period not in ('week','all') then raise exception 'bad ladder'; end if;
  if private.is_minor(v_uid) then
    return jsonb_build_object('hidden', true, 'reason', 'Area and city ladders are for 18+. Your friends, party and league boards still count.');
  end if;
  if private.ladder_stale(v_uid) then
    perform private.refresh_ladders();
  end if;
  v_id := case p_scope when 'area' then private.ladder_area(v_uid) else (select city_id from public.profiles where id = v_uid) end;
  if v_id is null then return jsonb_build_object('hidden', true, 'reason', 'Set your area in your profile to join the ladders.'); end if;
  select * into v_me from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period and user_id = v_uid;
  select count(*) into v_n from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period;
  select * into v_above from public.ladder_entries where scope = p_scope and scope_id = v_id and period = p_period
     and points > v_me.points order by points asc limit 1;
  return jsonb_build_object(
    'scope_name', case p_scope when 'area' then (select name from public.areas where id = v_id) else (select name from public.cities where id = v_id) end,
    'count', v_n, 'place', v_me.place, 'points', v_me.points,
    'arrow', case when v_me.prev_place is null then 0 else v_me.prev_place - v_me.place end,
    'top_percent', case when v_n > 0 and v_me.place is not null then greatest(1, ceil(100.0 * v_me.place / v_n))::int end,
    'next', case when v_above.user_id is null then null else jsonb_build_object(
        'name', (select coalesce(display_name, username) from public.profiles where id = v_above.user_id),
        'gap', v_above.points - v_me.points + 1) end,
    'passed_me', coalesce((select jsonb_agg(coalesce(p.display_name, p.username)) from public.ladder_entries e
        join public.profiles p on p.id = e.user_id
        where e.scope = p_scope and e.scope_id = v_id and e.period = p_period and e.user_id <> v_uid
          and v_me.prev_place is not null and e.prev_place > v_me.prev_place and e.place < v_me.place), '[]'::jsonb),
    'rows', coalesce((select jsonb_agg(private.player_card(e.user_id) || jsonb_build_object(
          'place', e.place, 'points', e.points, 'me', e.user_id = v_uid,
          'arrow', case when e.prev_place is null then 0 else e.prev_place - e.place end) order by e.place, e.user_id)
        from public.ladder_entries e
        where e.scope = p_scope and e.scope_id = v_id and e.period = p_period
          and (e.place <= 10 or e.place between coalesce(v_me.place, 0) - 5 and coalesce(v_me.place, 0) + 5)), '[]'::jsonb));
end $$;

