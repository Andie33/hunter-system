-- Health check: players, today's activity, scheduled jobs and their last failures. Read-only.
-- Run:  tools/sb.sh file admin/overview.sql
select
  (select count(*) from public.profiles where not is_bot) as real_players,
  (select count(*) from public.profiles where is_bot) as bots,
  (select count(distinct user_id) from public.xp_logs where day = public.pkt_today()) as active_today,
  (select coalesce(sum(amount), 0) from public.xp_logs where day = public.pkt_today()) as xp_today,
  (select count(*) from public.push_subscriptions) as push_devices,
  (select json_agg(json_build_object('job', jobname, 'schedule', schedule, 'active', active)) from cron.job) as jobs,
  (select json_agg(x) from (select j.jobname, d.status, d.start_time, left(d.return_message, 120) as message
                            from cron.job_run_details d join cron.job j on j.jobid = d.jobid
                            where d.status <> 'succeeded' order by d.start_time desc limit 5) x) as recent_job_failures;
