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
| Frontend | Flutter 3.50.1 (web target, PWA), Riverpod 3 (plain providers, no codegen), go_router, supabase_flutter. Note: Material is imported from `package:material_ui/material_ui.dart` in this Flutter version |
| Backend | Supabase free tier: Auth, Postgres + RLS, Postgres functions (RPC), pg_cron, Realtime (sparingly), Edge Functions (web push) |
| Supabase project | ref `tpdruaepnvuqlmofgbhj`, region ap-northeast-1 (Tokyo). URL + publishable key live in `app/lib/app/env.dart` (public values) |
| Hosting | GitHub Pages at https://andie33.github.io/hunter-system/ (repo is public), deployed by `.github/workflows/deploy.yml` on push to `main`. Cloudflare Pages deferred to public beta |
| Auth | Google sign-in only for now (email OTP + Brevo SMTP deferred to public beta) |
| Prayer times | `adhan` Dart package, client-side. Defaults: Karachi method, Hanafi Asr |

## Decisions made

- Hosting: GitHub Pages for the personal prototype (no extra accounts). No custom domain.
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

## How to work in this repo

- Flutter SDK: `/opt/flutter/bin` in the cloud container (install 3.50.1 if missing).
- Build exactly like CI: `cd app && flutter build web --release --base-href /hunter-system/ --no-web-resources-cdn --web-content-hash`.
- Database: `tools/sb.sh migrate` applies new `supabase/migrations/*.sql` + seeds via the Supabase
  Management API (token injected by the session's network proxy; never stored in the repo).
  `tools/sb.sh file supabase/tests/<test>.sql` runs a test (each test rolls itself back).
- PWA: our own `app/web/sw.js`; `app/web/flutter_bootstrap.js` deliberately omits Flutter's
  deprecated service worker (it would unregister ours). Routing uses hash URLs (`/#/install`),
  which GitHub Pages needs.
- Free Supabase projects pause after ~7 idle days (sign-in then fails). `.github/workflows/keepalive.yml`
  pings it every 2 days. If it's paused anyway: `curl -X POST https://api.supabase.com/v1/projects/tpdruaepnvuqlmofgbhj/restore`.

- Dev previews: build with `--dart-define=HS_DEV=true -o build/dev` and open `/#/dev` for screens with
  fake data (no sign-in needed; semantics enabled so Playwright can click by role/text). The
  deployed build never sets `HS_DEV`, so these screens are compiled out.

## Game engine (M2)

- XP curve: level L→L+1 costs `100·L` per stat; Hunter Level uses base `100 × number of public stats`
  on total public XP (≈ average stat level). Ranks by level: E 1, D 5, C 15, B 30, A 50, S 75
  (`rank_thresholds`).
- `private.award_xp()` is the only XP writer: daily cap (`app_settings.daily_xp_cap`, 1500), combo
  (+10% per back-to-back action within 30 min, max +50%), crit (`crit_chance` 10%, x2). Returns
  events (stat_level, stat_rank, hunter_level, overall_rank, class_change) for the client to celebrate.
- Class = top two public stats by XP (`classes`, 36 pairs). Awakening (`complete_awakening`) scores
  12 answers server-side; starting ranks max out at C.
- Public RPCs: `complete_awakening`, `complete_tutorial`, `my_dashboard`. Tests:
  `supabase/tests/m2_scoring.sql`.
- Sounds are synthesised with Web Audio in `app/web/index.html` (`hsSfx`, `hsHaptic`): no audio files.

## Daily loop (M3)

- Server builds each day lazily in `my_today()` (`private.ensure_day`): evaluates missed days since
  `user_streaks.last_evaluated_day`, then generates today: 2-min starter, penalty (yesterday missed/partial)
  or comeback (3+ zero days), 3 quests from the 3 focus stats, 1 side quest (0.7x XP). Quota 3 (busy: 1, rest: 0).
- Streak +1 on a cleared day; shield earned every 7 days (max 3) and auto-used on a miss.
  3 zero-activity days in a row → `rank_drops` row (warning UI; no real rank loss yet).
- Verified quests (`focus`, `reading`, `wakeup`) complete only from server logs (`private.sync_verified_quests`);
  `complete_quest` accepts only `self` quests. Focus can't be claimed before the planned time (server clock).
- App: Today / Focus / Habits tabs (`features/{quests,focus,habits}`); wake time, focus stats, rest day and
  busy mode in Settings. Dev preview `/#/dev/home` uses an in-memory fake (`devGameRepository`).
  Tests: `supabase/tests/m3_daily_loop.sql`.

## Gym, journal, Deen (M4)

- Gym: `log_workout(sets jsonb, minutes, program, day_index, title)` stores sets, flags PRs (estimated 1RM, Epley,
  reps capped at 12), gives STR XP (20 + 6/set, max 200, +25 per PR, first 2 workouts/day) and recomputes
  `muscle_ranks` (best lift ÷ body weight ÷ exercise standard; 1.0 = B; −1 tier per 3 idle weeks after 2).
  60 exercises + 4 programs in `supabase/seed/gym_library.sql`. Body weight is private (`set_body_weight`).
- Journal: `submit_journal_entry` verifies (50+ words free, prompts answered, typing time ≥ 0.5 s/word, < half
  pasted) and writes metadata to `journal_log`; scoring only reads `journal_log`. Owner can edit/delete entries.
- Deen: client writes `deen_*` directly (owner-only RLS, all ops). Prayer times via `adhan` (Karachi, Hanafi).
- Quest verifications now include `workout` and `journal`. Tests: `supabase/tests/m4_gym_journal_deen.sql`.
- App tabs: Today / Gym / Focus / You (hub: journal, quit streaks, Deen, settings).

## Rewards (M5)

- `private.award_xp` now multiplies by the equipped title's `xp_mult` and ends with `private.after_award(...)`
  (a hook: M5 grants titles via `private.check_titles`; M6 adds feed events). Replace the hook, not award_xp.
- Tasks: overdue/postponed 3x → boss (100 HP, +15/day, max 300); steps hit for max/(steps+1) (crit x2, server RNG)
  but can't kill; `complete_task` is the final blow (DIS 100 + max/2, epic chest). `private.tick_tasks` runs on read.
- Dungeons: one self-reported floor per PKT day, a missed day fails the run (`tick_dungeons`), last floor = boss
  (reward XP + title + rare chest). Chests: day cleared (common, granted lazily in `my_rewards`), boss (epic),
  dungeon (rare); `open_chest` rolls a cosmetic server-side. `save_avatar` validates ownership + rank locks.
- Seeds: `supabase/seed/rewards_reference.sql`. Tests: `supabase/tests/m5_rewards.sql`. Recap image shared via
  `hsSharePng` in `web/index.html` (Web Share API, else download).

## Social + bots (M6)

- Bots: 4 `auth.users` rows (ids `b0700000-0000-4000-8000-00000000000{1..4}`, `@bots.invalid`, banned, no password) with
  `profiles.is_bot` and `bot_profiles.personality` (gym / study / flaky / rival). pg_cron job `hunter-bots-hourly` runs
  `private.simulate_bots()` at :07; each bot acts through the normal RPCs via `private.bot_as` (sets jwt claims).
  The rival rubber-bands to 0.97-1.04x the top real player's XP. Bots auto-accept friend requests and duels.
- Social tables are server-only (no grants); clients use RPCs (`my_feed`, `friends_board`, `my_rival`, `my_duels`,
  `my_party`, `search_players`, ...). Other players appear only via `private.player_card` (area hidden for 13-17).
  `notifications` is the one table with own-row SELECT. Feed rows come from triggers/`after_award`; never journal/Deen.
- App: 5 tabs Today / Gym / Focus / Social / You; bell in the app bar; `/compare/:id`, `/notifications`.
  Tests: `supabase/tests/m6_social.sql`.

## Competition (M7)

- Leagues: `league_members` per week (tier 1-6 Bronze..Sovereign, groups of <= 50), seat assigned lazily by
  `private.ensure_league`; `close_league_weeks` (lazy + cron Mon 00:10 PKT) sets places, top/bottom 20% up/down
  (groups of 3+). 6-week `seasons`, one-tier soft reset. Ladder points weight XP by `stat_defs.ladder_weight`.
- Ladders: `ladder_entries` snapshot (cron every 10 min, or on read when stale / reader missing); `prev_place` = place
  at the start of the PKT day (rank arrows, "passed you"). Under-18s never appear on area/city ladders or area roles.
- Area wars: monthly per city (`area_wars`, closed by `close_area_wars`, winners get `area_champion`). Area roles
  (captain, last week's MVP, #1 per stat) are computed in `area_war()`. `my_comparison()` = you vs past you,
  people-like-you percentile, social proof.
- Raids: `raids` + `raid_members` (each member gets a real focus session; the raid screen keeps the screen awake via `hsKeepAwake`). Leaving (tab hidden, Abandon, or giving up
  the focus session) fails it for all; `finish_raid` needs every human to have pinged near the end.
- App: Social > ARENA tab; `/raid` from the Focus tab. Tests: `supabase/tests/m7_competition.sql`.

## Web push (M8)

- `push_subscriptions` (own select/delete; insert via `save_push_subscription`). Trigger on `notifications` insert calls
  the `send-push` Edge Function (`supabase/functions/send-push`, verify_jwt off) through pg_net with header
  `x-hook-secret` (Vault secret `push_hook_secret` = function secret `PUSH_HOOK_SECRET`). Quiet hours 23:00-07:00 PKT.
- Secrets live only in Supabase: `VAPID_PRIVATE_KEY`, `VAPID_PUBLIC_KEY`, `VAPID_SUBJECT`, `PUSH_HOOK_SECRET`.
  The VAPID public key is also in `env.dart` (public). Redeploy the function with
  `curl -X POST "https://api.supabase.com/v1/projects/<ref>/functions/deploy?slug=send-push" -F metadata=... -F file=@index.ts`.
- Browser side: `hsPushState/hsPushSubscribe/hsPushUnsubscribe` in `web/index.html`, `push`/`notificationclick` in
  `web/sw.js`, toggle in Settings. iPhone needs Add to Home Screen first. Cron `hunter-evening-reminder` 20:00 PKT.
  Tests: `supabase/tests/m8_push.sql`.

## Start over (reset)

- `reset_my_progress('RESET')` (Settings > Start over) runs `private.wipe_player`: deletes the caller's rows in every
  table with an ON DELETE CASCADE FK to `profiles` (except `user_settings`, `push_subscriptions`, `bot_profiles`) and
  sets the profile back to not awakened (username/area/signup number kept). `xp_logs_guard` allows deletes only for
  the user named in the transaction-local setting `hunter.reset_user`. If no other real player is awakened, the bots
  are deleted and recreated (`private.reset_bots` -> `private.create_bots`). Tests: `supabase/tests/m9_reset.sql`.

## Themes + motion (UI polish)

- 5 palettes in `app/lib/app/theme.dart` (`hsPalettes`: system, daylight (light), crimson, emerald, amethyst), picked in
  Settings > Theme, saved in localStorage `hs.theme`. `HsColors.*` are **getters** on `HsColors.current`, so never put them
  in `const` expressions or default parameter values (use `Color? x` + `x ?? HsColors.cyan`). On a switch `main.dart`
  rebuilds every element (state kept); CustomPainters keep `final HsPalette pal = HsColors.current` and compare it in
  `shouldRepaint`. `index.html` `hsSetChrome` matches splash + status bar colours. Use `HsColors.good` for "up" green.
- Motion helpers in `core/widgets/motion.dart`: `HsLoader` (spinner appears only after 250 ms), `FadeIn` (+ `FadeIn.stagger(i)`),
  `Pressable`. Bottom tabs fade on switch; pages use a fade + rise transition.
- Gym figure `features/gym/presentation/body_map.dart`: bezier-path body (200x400 box, left half mirrored), muscles by
  code, tap for details, FRONT/BACK flip (or swipe). Dev preview `/#/dev/settings` shows the theme picker.

## Conventions

- Flutter code in `app/`, feature-first: `lib/features/<feature>/{data,domain,presentation}`.
  Shared UI in `lib/core/widgets`.
- SQL in `supabase/migrations/` (one or more migrations per build step, never edit an applied
  migration — add a new one). Seed data in `supabase/seed/`. Admin scripts in `admin/`.
- System messages mix English and Roman Urdu ("Quest Complete! Shabash, +250 XP").
- Mobile-first, light on bundle size and animation cost (budget Android phones).
- Before shipping DB changes run every `supabase/tests/*.sql`, including `security_audit.sql` (checks grants,
  RLS, search_path, anon access, bot sign-in).
- Work one build step at a time; after each step, give phone test instructions and wait for
  the owner's confirmation. Explain setup steps simply (owner is vibe coding).

## Progress

Milestones (details in `docs/PLAN.md`). Test on phone after each milestone.

- [x] Plan approved, repo created (`Andie33/hunter-system`)
- [x] M0. Accounts: Supabase project created (GitHub Pages replaces Cloudflare)
- [x] M1. Live app: skeleton, installable PWA, auto deploy, Google sign-in, profile + areas
- [x] M2. Game engine: System UI kit, server scoring (XP, cap, combos, crits, ranks, classes), Awakening onboarding
- [x] M3. Daily loop: quests, 2-min starters, penalty/comeback, streaks/shields/rest/busy, focus timer, reading, wake-up, quit streaks, basic minor stats (built; owner said to continue through all milestones)
- [x] M4. Your stats: STR gym tracker, journal (WIS), Deen (private)
- [x] M5. Extras: procrastination boss, dungeons, titles, chests, simple avatar, end-of-day recap card
- [x] M6. Bots + social: 4 bots + hourly simulation, friends, party + vows, rival, duels, feed + reactions, friends board
- [x] M7. Competition: area/city ladders, league, area wars, co-focus raids with bots, comparison features
- [x] M8. (Optional) Web push notifications
- [x] Wrap-up: README, admin SQL scripts (incl. remove bots), light security review
