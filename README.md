# Hunter System (working name)

Gamified self-improvement PWA prototype for Islamabad. Real actions → XP, stats and E→S ranks.

**Live app:** https://andie33.github.io/hunter-system/

See `CLAUDE.md` (rules + progress) and `docs/PLAN.md` (plan + schema).

## What's in the prototype

- **Daily loop:** 3 quests from your focus stats, 2-minute starters, penalty/comeback days, streaks with
  shields, rest day and busy mode, focus timer, reading log, wake-up check-in, quit streaks.
- **Stats:** gym tracker with PRs and muscle ranks (STR), verified journal (WIS), private Deen tracker
  (no XP, owner-only), 9 public stats, Hunter Level, E→S ranks, 36 classes.
- **Rewards:** procrastination bosses, dungeons, titles (some give an XP bonus), chests, avatar, day recap card.
- **Social:** friends, feed with reactions, weekly rival, duels, party with party streak and vows,
  notifications, stat compare.
- **Competition:** weekly leagues (Bronze → Sovereign, 6-week seasons), area and city ladders with rank
  arrows, monthly area wars, area captain / MVP / #1 per stat, co-focus raids, "you vs past you".
- **Push:** web push for quests waiting, vows, duels, rival alerts (quiet 11 pm–7 am PKT).
- **4 bots** (labelled BOT) play hourly so the social side has activity. `admin/remove_bots.sql` removes them.

## Repo layout

| Path | What |
|---|---|
| `app/` | Flutter web app (PWA) |
| `supabase/migrations/` | Database schema (SQL), applied in order |
| `supabase/seed/` | Seed data (Islamabad areas, …) |
| `supabase/tests/` | Security tests per milestone + `security_audit.sql` (run against the live DB, roll back) |
| `supabase/functions/send-push/` | Edge Function that sends web pushes |
| `admin/` | Admin SQL scripts (overview, pause/remove bots, merge areas). See `admin/README.md` |
| `tools/sb.sh` | Run SQL / apply migrations through the Supabase Management API |
| `.github/workflows/deploy.yml` | Builds and publishes the app to GitHub Pages |

## Configuration

No secret environment variables are needed to build the app. The Supabase URL and
publishable key are public and live in `app/lib/app/env.dart` (they can be overridden with
`--dart-define=SUPABASE_URL=… --dart-define=SUPABASE_KEY=…`).

Server-only secrets (never in the repo) are stored in Supabase: Edge Function secrets
`VAPID_PRIVATE_KEY`, `VAPID_PUBLIC_KEY`, `VAPID_SUBJECT`, `PUSH_HOOK_SECRET`, and the Vault secret
`push_hook_secret` (same value as `PUSH_HOOK_SECRET`).

To run `tools/sb.sh` outside the cloud session, set `SUPABASE_ACCESS_TOKEN` to a Supabase
personal access token (supabase.com → Account → Access Tokens). Never commit it.

## One-time setup (owner)

1. **GitHub Pages:** repo → Settings → Pages → Source: **GitHub Actions**.
2. **Google sign-in:** create a Google OAuth client (Web) with redirect URI
   `https://tpdruaepnvuqlmofgbhj.supabase.co/auth/v1/callback`, then paste its Client ID and
   Secret into Supabase → Authentication → Sign In / Providers → Google.
3. Supabase → Authentication → URL Configuration already allows
   `https://andie33.github.io/hunter-system/**` (set via API).

## Deploy

Push to `main` → GitHub Actions builds and publishes (about 3–5 minutes). Progress: repo → **Actions** tab.

## Install on a phone

- **Android (Chrome):** open the link → ⋮ menu → *Add to Home screen / Install app*.
- **iPhone (Safari):** open the link → Share ↑ → *Add to Home Screen* → *Add*.

The app also has an in-app guide: *How to install this app on your phone*.

## Tests

```bash
for t in supabase/tests/*.sql; do echo "$t: $(tools/sb.sh file $t)"; done
```

Each prints `ALL PASSED` (or the first failure) and rolls back. Dev previews with fake data: build with
`--dart-define=HS_DEV=true` and open `/#/dev`.

## Notes and limits

- Free Supabase projects pause after about 7 idle days; `.github/workflows/keepalive.yml` pings it every 2 days.
- Activity is self-reported (except server-timed focus, verified journal metadata and logged workouts); the
  daily XP cap and lower ladder weights for easy-to-fake stats limit abuse.
- Deferred to the public beta: email login, sisters-only mode, block/report, group ladders/wars, admin UI.
