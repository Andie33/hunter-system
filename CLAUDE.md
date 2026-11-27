# Hunter System (working name)

Gamified self-improvement app that turns real life into an RPG. A "System" gives daily
quests, real actions raise stats, and players climb E→S ranks against friends and others
in their area of the city. Goal: pull people away from procrastination and doomscrolling.

This repo is the **web prototype (installable PWA)**. Long-term target: public beta in
**Islamabad, Pakistan** (Muslim audience, anyone 13+). **Current scope: a personal prototype
for the owner only**, with 4 simulated bot players so social/competitive features show real
activity. The Flutter code will be reused for the native iOS/Android app later.

Full original brief and detailed plan/schema: see `docs/PLAN.md`.

## Stack

| Layer | Choice |
|---|---|
| Frontend | Flutter (web target, PWA), Riverpod (codegen), go_router, supabase_flutter |
| Backend | Supabase free tier: Auth, Postgres + RLS, Postgres functions (RPC), pg_cron, Realtime (sparingly), Edge Functions (web push) |
| Region | Supabase Mumbai (ap-south-1) |
| Hosting | Cloudflare Pages (`*.pages.dev`, no custom domain yet), deployed by GitHub Actions |
| Auth | Google sign-in only for now (email OTP + Brevo SMTP deferred to public beta) |
| Prayer times | `adhan` Dart package, client-side. Defaults: Karachi method, Hanafi Asr |

## Decisions made

- Hosting: Cloudflare Pages. No custom domain for now.
- Minimum age **13**. Under-18 accounts never show their area publicly and are excluded from
  public area/city ladders; they appear only on friends / party / league boards.
- Journal & Deen privacy: **owner-only RLS** (no client-side encryption in the prototype).
  Privacy text must honestly state that the admin does not read entries.
- Block + report exist from the first social step.
- **Personal-prototype scope:** owner is the only real user. Skipped for now (kept in
  `docs/PLAN.md` for later): Brevo/email login, sisters-only mode, block/report, group wars,
  admin UI (SQL scripts only), exhaustive test suites. Security rules below still apply.
- **Bots:** 4 bot profiles (`profiles.is_bot = true`), clearly labelled "BOT" in the UI, each
  with a personality (gym regular, studious, inconsistent streak-breaker, rubber-band rival
  that stays near the owner's XP). An hourly pg_cron job simulates their activity through the
  same server functions/tables real players use. Removable with one admin SQL script.
- Original identity only: no anime names, characters, art, logos or copied UI. Placeholder art.

## Non-negotiable security rules

1. The client **never** writes XP, levels, ranks, league placement or leaderboard data.
   Those tables have SELECT policies only (or none). All mutations go through
   `SECURITY DEFINER` Postgres functions that check `auth.uid()` and use
   `set search_path = ''` (fully-qualified names).
2. `xp_logs` is append-only (trigger blocks UPDATE/DELETE). It never stores journal or Deen content.
3. `journal_*` and `deen_*` tables: owner-only RLS on every operation, never joined into
   public views, never read by scoring functions (Deen earns nothing), excluded from analytics.
   Each has a delete-all function.
4. Other users only ever see data through safe views (e.g. `public_profiles`).
5. Every RLS-protected table gets pgTAP tests in `supabase/tests/`.
6. Randomness (crits, chests) is generated server-side.
7. "Day" = Asia/Karachi calendar day, computed on the server.
8. Never commit secrets. Public values (Supabase URL, anon/publishable key) are fine in config;
   everything else lives in GitHub Actions secrets or Supabase secrets.

## Conventions

- Flutter code in `app/`, feature-first: `lib/features/<feature>/{data,domain,presentation}`.
  Shared UI in `lib/core/widgets`.
- SQL in `supabase/migrations/` (one or more migrations per build step, never edit an applied
  migration — add a new one). Seed data in `supabase/seed/`. Admin scripts in `admin/`.
- System messages mix English and Roman Urdu ("Quest Complete! Shabash, +250 XP").
- Mobile-first, light on bundle size and animation cost (budget Android phones).
- Work one build step at a time; after each step, give phone test instructions and wait for
  the owner's confirmation. Explain setup steps simply (owner is vibe coding).

## Progress

Milestones (details in `docs/PLAN.md`). Test on phone after each milestone.

- [x] Plan approved, repo created (`Andie33/hunter-system`)
- [ ] M0. Accounts: Cloudflare + API token in GitHub secrets, Supabase project
- [ ] M1. Live app: skeleton, installable PWA, auto deploy, Google sign-in, profile + areas
- [ ] M2. Game engine: System UI kit, server scoring (XP, cap, combos, crits, ranks, classes), Awakening onboarding
- [ ] M3. Daily loop: quests, 2-min starters, penalty/comeback, streaks/shields/rest/busy, focus timer, reading, wake-up, quit streaks, basic minor stats
- [ ] M4. Your stats: STR gym tracker, journal (WIS), Deen (private)
- [ ] M5. Extras: procrastination boss, dungeons, titles, chests, simple avatar, end-of-day recap card
- [ ] M6. Bots + social: 4 bots + hourly simulation, friends, party + vows, rival, duels, feed + reactions, friends board
- [ ] M7. Competition: area/city ladders, league, area wars, co-focus raids with bots, comparison features
- [ ] M8. (Optional) Web push notifications
- [ ] Wrap-up: README, admin SQL scripts (incl. remove bots), light security review
