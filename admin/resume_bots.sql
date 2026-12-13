-- Restarts the hourly bot simulation (minute 7 of every hour).   Run:  tools/sb.sh file admin/resume_bots.sql
select cron.schedule('hunter-bots-hourly', '7 * * * *', 'select private.simulate_bots()');
