# Hunter System (working name)

Gamified self-improvement PWA prototype for Islamabad. Real actions → XP, stats and E→S ranks.

**Live app:** https://andie33.github.io/hunter-system/

See `CLAUDE.md` (rules + progress) and `docs/PLAN.md` (plan + schema).

## Repo layout

| Path | What |
|---|---|
| `app/` | Flutter web app (PWA) |
| `supabase/migrations/` | Database schema (SQL), applied in order |
| `supabase/seed/` | Seed data (Islamabad areas, …) |
| `supabase/tests/` | Security tests (run against the live DB, roll back) |
| `tools/sb.sh` | Run SQL / apply migrations through the Supabase Management API |
| `.github/workflows/deploy.yml` | Builds and publishes the app to GitHub Pages |

## Configuration

No secret environment variables are needed to build the app. The Supabase URL and
publishable key are public and live in `app/lib/app/env.dart` (they can be overridden with
`--dart-define=SUPABASE_URL=… --dart-define=SUPABASE_KEY=…`).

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
