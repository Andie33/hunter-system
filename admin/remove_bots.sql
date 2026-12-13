-- Removes the 4 bot players and everything they did (feed, reactions, duels, league seats,
-- friendships, party seats, XP history). Run once with:  tools/sb.sh file admin/remove_bots.sql
-- Your own account and data are not touched (your duels/raids with bots disappear with them).
begin;
select cron.unschedule('hunter-bots-hourly') where exists (select 1 from cron.job where jobname = 'hunter-bots-hourly');

-- xp_logs is append-only for everyone; lift that for this one transaction only.
alter table public.xp_logs disable trigger xp_logs_append_only;
delete from auth.users where id in (select id from public.profiles where is_bot);
alter table public.xp_logs enable trigger xp_logs_append_only;

-- ladders are rebuilt without them
select private.refresh_ladders();
select count(*) as bots_left from public.profiles where is_bot;
commit;
