-- Stops the hourly bot simulation (bots stay visible but go idle and slowly look "dusty").
-- Undo with admin/resume_bots.sql.   Run:  tools/sb.sh file admin/pause_bots.sql
select cron.unschedule('hunter-bots-hourly') where exists (select 1 from cron.job where jobname = 'hunter-bots-hourly');
