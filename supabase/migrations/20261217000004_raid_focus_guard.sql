-- A raid's focus session is finished/abandoned only through the raid (no double XP, and
-- giving up from the Focus tab counts as leaving the raid).
create or replace function public.finish_focus(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_f public.focus_sessions;
  v_award jsonb;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if exists (select 1 from public.raid_members where focus_id = p_id) then raise exception 'finish it from the raid screen'; end if;
  select * into v_f from public.focus_sessions where id = p_id and user_id = v_uid for update;
  if not found or v_f.status <> 'active' then raise exception 'no active session'; end if;
  if now() < v_f.started_at + make_interval(mins => v_f.planned_min) - interval '15 seconds' then
    raise exception 'session not finished yet';
  end if;
  update public.focus_sessions set status = 'done', ended_at = now() where id = p_id;
  v_award := private.award_xp(v_uid, 'INT', v_f.planned_min * 2, 'focus', p_id::text,
                              'Focus session', true, true) || jsonb_build_object('quest_title', 'Focus session complete');
  return jsonb_build_object('award', v_award, 'quests', private.sync_verified_quests(v_uid));
end $$;

create or replace function public.abandon_focus(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_raid bigint;
begin
  select m.raid_id into v_raid from public.raid_members m join public.raids r on r.id = m.raid_id
   where m.focus_id = p_id and m.user_id = auth.uid() and r.status = 'active';
  if v_raid is not null then perform private.fail_raid(v_raid, auth.uid()); return; end if;
  update public.focus_sessions set status = 'abandoned', ended_at = now()
   where id = p_id and user_id = auth.uid() and status = 'active';
end $$;

-- finish_raid: only sessions still running earn focus XP.
create or replace function public.finish_raid(p_id bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_r public.raids;
  m record;
  v_award jsonb;
  v_mine jsonb;
  v_loot jsonb;
  v_rarity text;
begin
  select * into v_r from public.raids where id = p_id for update;
  if not found or not exists (select 1 from public.raid_members where raid_id = p_id and user_id = v_uid) then raise exception 'not your raid'; end if;
  if v_r.status = 'done' then raise exception 'already finished'; end if;
  if v_r.status <> 'active' then raise exception 'raid failed'; end if;
  if now() < v_r.ends_at - interval '15 seconds' then raise exception 'raid not finished yet'; end if;
  if exists (select 1 from public.raid_members rm join public.profiles p on p.id = rm.user_id
             where rm.raid_id = p_id and not p.is_bot and rm.last_seen < v_r.ends_at - interval '2 minutes') then
    perform private.fail_raid(p_id, (select rm.user_id from public.raid_members rm join public.profiles p on p.id = rm.user_id
                                     where rm.raid_id = p_id and not p.is_bot order by rm.last_seen limit 1));
    raise exception 'raid failed: someone left early';
  end if;
  update public.raids set status = 'done' where id = p_id;
  v_rarity := case when v_r.minutes >= 50 then 'rare' else 'common' end;
  for m in select rm.user_id, rm.focus_id from public.raid_members rm where rm.raid_id = p_id loop
    v_award := null;
    update public.focus_sessions set status = 'done', ended_at = now() where id = m.focus_id and status = 'active';
    if found then
      v_award := private.award_xp(m.user_id, 'INT', v_r.minutes * 2, 'focus', m.focus_id::text, 'Co-focus raid', true, true);
    end if;
    v_loot := private.award_xp(m.user_id, 'INT', v_r.minutes, 'raid', p_id::text, 'Raid loot', false, true);
    perform private.grant_chest(m.user_id, v_rarity, 'raid', p_id::text);
    perform private.sync_verified_quests(m.user_id);
    if m.user_id = v_uid then
      v_mine := jsonb_build_object('award', v_award || jsonb_build_object('quest_title', 'Raid cleared'),
                                   'loot', v_loot || jsonb_build_object('quest_title', 'Raid loot'), 'chest', v_rarity);
    end if;
  end loop;
  return v_mine;
end $$;
