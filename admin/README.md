# Admin scripts

There is no admin screen in the prototype. These SQL scripts run against the live database with
`tools/sb.sh file admin/<script>.sql` (from a Claude Code cloud session, where the Supabase token is
injected by the network proxy, or locally with `SUPABASE_ACCESS_TOKEN` set).

| Script | What it does |
|---|---|
| `overview.sql` | Player counts, today's XP, push devices, scheduled jobs and their recent failures. Read-only. |
| `pause_bots.sql` / `resume_bots.sql` | Stop / restart the hourly bot simulation. |
| `remove_bots.sql` | Deletes the 4 bots and everything they did. Permanent. |
| (in the app) | Settings > Start over erases the signed-in player's progress (and restarts the bots when they are the only real player). |
| `merge_area.sql` | Merge a small area into a neighbour for ladders and area wars (edit names first). |

Scheduled jobs (pg_cron): `hunter-bots-hourly` (:07 every hour), `hunter-ladders` (every 10 min),
`hunter-leagues-weekly` (Mon 00:10 PKT), `hunter-area-wars` (daily 00:15 PKT, closes last month's war),
`hunter-evening-reminder` (20:00 PKT).
