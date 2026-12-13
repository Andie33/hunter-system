-- Fix: loop variable name clashed with the CTE alias in close_league_weeks.
create or replace function private.close_league_weeks()
returns void language plpgsql security definer set search_path = '' as $$
declare v record; v_ws date := private.week_start();
begin
  if not exists (select 1 from public.league_members where week_start < v_ws and result is null) then return; end if;
  update public.league_members m set final_points = private.points_between(m.user_id, m.week_start, m.week_start + 6)
   where m.week_start < v_ws and m.result is null;
  with ranked as (
    select week_start, user_id, tier,
           row_number() over (partition by week_start, tier, group_no order by final_points desc, user_id) as place,
           count(*) over (partition by week_start, tier, group_no) as n,
           final_points
    from public.league_members where week_start < v_ws and result is null)
  update public.league_members m
     set final_place = r.place, group_size = r.n,
         result = case
           when r.n >= 3 and r.tier < 6 and r.final_points > 0 and r.place <= greatest(1, r.n / 5) then 'up'
           when r.n >= 3 and r.tier > 1 and r.place > r.n - greatest(1, r.n / 5) then 'down'
           else 'stay' end
    from ranked r
   where m.week_start = r.week_start and m.user_id = r.user_id;
  for v in select * from public.league_members where week_start = v_ws - 7 and result is not null
             and not exists (select 1 from public.notifications n where n.user_id = league_members.user_id
                               and n.kind = 'league' and n.created_at > now() - interval '6 days') loop
    perform private.notify(v.user_id, 'league',
      case v.result when 'up' then 'Promoted to ' || private.tier_name(v.tier + 1) || '!'
                    when 'down' then 'Dropped to ' || private.tier_name(v.tier - 1)
                    else 'League week closed' end,
      format('You finished #%s of %s with %s XP.', v.final_place, v.group_size, v.final_points));
    if v.result = 'up' then
      insert into public.feed_events (user_id, kind, payload)
      values (v.user_id, 'league_up', jsonb_build_object('tier', private.tier_name(v.tier + 1)));
    end if;
  end loop;
end $$;

revoke execute on function private.close_league_weeks() from public, anon, authenticated;
