-- M8: web push. Each new row in public.notifications is pushed to the player's devices by the
-- send-push Edge Function (called through pg_net with a shared secret kept in Vault).
-- Quiet hours 23:00-07:00 PKT (the in-app bell still shows everything). Evening reminder at 20:00 PKT.
create extension if not exists pg_net;

create table public.push_subscriptions (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  endpoint   text not null unique check (endpoint like 'https://%'),
  p256dh     text not null,
  auth       text not null,
  created_at timestamptz not null default now()
);
alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from anon, authenticated;
grant select, delete on public.push_subscriptions to authenticated;
create policy "own rows" on public.push_subscriptions for select to authenticated using (user_id = (select auth.uid()));
create policy "own delete" on public.push_subscriptions for delete to authenticated using (user_id = (select auth.uid()));

create function public.save_push_subscription(p_endpoint text, p_p256dh text, p_auth text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if p_endpoint not like 'https://%' or length(p_endpoint) > 1000 or length(p_p256dh) > 200 or length(p_auth) > 100 then
    raise exception 'bad subscription';
  end if;
  insert into public.push_subscriptions (user_id, endpoint, p256dh, auth) values (auth.uid(), p_endpoint, p_p256dh, p_auth)
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth;
end $$;

create function private.push_on_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_subs jsonb;
  v_hour integer := extract(hour from now() at time zone 'Asia/Karachi');
begin
  if v_hour >= 23 or v_hour < 7 then return new; end if;
  select jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth)) into v_subs
  from public.push_subscriptions where user_id = new.user_id;
  if v_subs is null then return new; end if;
  perform net.http_post(
    url := 'https://tpdruaepnvuqlmofgbhj.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json',
                 'x-hook-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'push_hook_secret')),
    body := jsonb_build_object('subs', v_subs, 'title', new.title, 'body', new.body, 'kind', new.kind));
  return new;
exception when others then
  return new;   -- a push problem must never block the notification itself
end $$;
create trigger push_notification after insert on public.notifications
  for each row execute function private.push_on_notification();

-- 20:00 PKT nudge for real players who haven't cleared today, plus unchecked vows.
create function private.evening_reminders()
returns void language plpgsql security definer set search_path = '' as $$
declare p record; v_today date := public.pkt_today(); v_done integer; v_streak integer; v integer; v_rest text; v_quota integer;
begin
  for p in select pr.id from public.profiles pr where not pr.is_bot and pr.awakened_at is not null loop
    v_rest := (select kind from public.rest_days where user_id = p.id and day = v_today);
    v_quota := case when v_rest = 'busy' then 1 else 3 end;
    select count(*) filter (where status = 'done') into v_done from public.daily_quests where user_id = p.id and day = v_today;
    select current into v_streak from public.user_streaks where user_id = p.id;
    if coalesce(v_rest, '') <> 'rest' and v_done < v_quota then
      perform private.notify(p.id, 'quest', 'Your quests are waiting',
        format('%s of %s done today.', v_done, v_quota) ||
        case when coalesce(v_streak, 0) > 0 then format(' Your %s-day streak is on the line.', v_streak) else ' A 2-minute starter counts.' end);
    end if;
    select count(*) into v from public.vows w where w.user_id = p.id and w.status = 'active'
       and not exists (select 1 from public.vow_checkins c where c.vow_id = w.id and c.day = v_today);
    if v > 0 then
      perform private.notify(p.id, 'vow', 'Vow check-in', 'Your party is watching. Mark today''s vow as kept.');
    end if;
  end loop;
end $$;
select cron.schedule('hunter-evening-reminder', '0 15 * * *', 'select private.evening_reminders()');

revoke execute on all functions in schema private from public, anon, authenticated;
revoke execute on function public.save_push_subscription(text, text, text) from public, anon;
grant execute on function public.save_push_subscription(text, text, text) to authenticated;
