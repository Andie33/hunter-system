# Hunter System — build plan, schema and structure

Original brief: `docs/BRIEF.md`. Project rules and progress: `CLAUDE.md`.

## Platform notes

- **Flutter web size:** first visit downloads ~2–3 MB (cached after). Mitigate with a light
  HTML splash, deferred loading of big features, small assets.
- **Service worker:** Flutter's generated one is deprecated, so we ship our own `web/sw.js`
  (app-shell caching + push).
- **Email:** Supabase's built-in SMTP only reaches project team members and is heavily rate
  limited, so we use Brevo (300 emails/day free). Without our own domain, some emails may land
  in spam; Google sign-in is the smoother path. Buy a domain later to fix deliverability.
- **Supabase free tier:** 200 concurrent Realtime connections (Realtime only for raids + live
  feed; leaderboards are precomputed snapshots), 500 MB DB, project pauses after 7 days idle.
- **Self-reported data** is trusted in the prototype; daily XP cap + lower ladder weights +
  server-side randomness limit abuse.
- **Web push on iPhone** only works after Add to Home Screen (iOS 16.4+).

## Folder structure

```
hunter-system/
├── CLAUDE.md  README.md  TESTING.md
├── docs/                      # BRIEF.md, PLAN.md
├── .github/workflows/deploy.yml   # build Flutter web → Cloudflare Pages
├── app/                       # Flutter project
│   ├── web/                   # index.html, manifest.json, sw.js, icons/
│   ├── assets/                # sfx/, avatar_layers/, images/
│   └── lib/
│       ├── main.dart
│       ├── app/               # router, theme, env config
│       ├── core/              # supabase client, PKT time, sfx, haptics, strings
│       │   └── widgets/       # SystemPopup, XpBar, XpTicker, RankBadge, LevelUpOverlay
│       └── features/<name>/{data,domain,presentation}
│           auth, onboarding, awakening, install_guide, settings, quests, stats, boss,
│           dungeons, titles, chests, recap, strength, intellect, discipline, journal,
│           deen, other_stats, focus, social, leaderboards, leagues, area_wars, feed,
│           avatar, notifications
├── supabase/
│   ├── migrations/            # numbered SQL migrations
│   ├── seed/                  # areas, exercises, quest_library, titles, dungeons, classes, cosmetics
│   ├── functions/send-push/   # Edge Function (VAPID web push)
│   └── tests/                 # pgTAP: RLS + scoring
└── admin/                     # SQL scripts: seasons, areas, cities, groups
```

## Schema (grouped)

Security model: clients read via RLS; game state changes only through server functions
(`complete_quest`, `log_workout`, `submit_journal_entry`, `finish_focus_session`,
`complete_awakening`, `open_chest`, ...). Internal helpers (`award_xp`, `recompute_ranks`,
`generate_daily_quests`) are not executable by clients. pg_cron: daily rollover 00:05 PKT,
weekly leagues/rivals, monthly area wars, leaderboard snapshots every 10 min.

**Reference / config:** `cities`, `areas` (merged_into_area_id), `area_neighbors`, `groups`
(university/workplace/gym/other), `stat_defs` (STR, INT, DIS, WIS, AGI, VIT, CHA, WLT, CRF,
BAL; ladder_weight, is_public), `classes`, `rank_thresholds`, `app_settings`.

**Users:** `profiles` (username, display_name, age_range, gender, city, area, main_goal,
class, hunter_level, overall_rank, signup_number, last_active_at, sisters_only,
busy_mode_until, is_admin), `user_settings`, `group_members`, `push_subscriptions`,
`awakening_results` (private), `blocks`, `reports`. View `public_profiles` (safe columns).

**Progression (server-written only):** `user_stats`, `sub_stat_ranks`, `xp_logs`
(append-only), `daily_progress`, `streaks` (with shields), `rest_days`.

**Quests / anti-procrastination:** `quest_library`, `quests`, `tasks`, `bosses`,
`boss_subtasks`, `dungeons`, `dungeon_runs`.

**STR:** `muscles`, `exercises`, `programs`, `program_days`, `program_exercises`,
`user_programs`, `workouts`, `workout_sets`, `muscle_ranks`, `body_metrics` (private).

**Other stats:** `focus_sessions`, `reading_logs`, `courses`, `checkins`, `quit_streaks`,
`activity_logs` (generic self-reports for AGI/VIT/CHA/WLT/CRF).

**Private (owner-only RLS):** `journal_entries`; `deen_settings`, `deen_salah`,
`deen_quran`, `deen_hifz`, `deen_adhkar`, `deen_tasbeeh`, `deen_fasts`, `deen_good_deeds`.

**Rewards / cosmetics:** `titles`, `user_titles`, `cosmetics`, `inventory`, `chests`, `avatars`.

**Social:** `friendships`, `friend_invites`, `parties`, `party_members`, `vows`,
`vow_witnesses`, `rivals`, `duels`, `feed_events`, `reactions`, `notifications`.

**Competition:** `seasons`, `leagues`, `league_members`, `leaderboard_snapshots`,
`area_wars`, `area_war_entries`, `group_wars`, `area_roles`, `title_holders`,
`co_focus_raids`, `raid_members`, `race_events`.

## Current scope: personal prototype (owner + 4 bots)

Milestones M0–M8 are listed in `CLAUDE.md`. The bots are `profiles.is_bot = true` rows driven
by an hourly pg_cron simulation that goes through the same server functions as real players.

Deferred until the public beta: Brevo/email OTP, sisters-only mode, block/report, group wars,
admin UI, exhaustive pgTAP suites, minors handling on public boards.

## Original full build steps (public-beta scope, kept for later)

**A. Foundation**
0. Accounts: GitHub (done), Cloudflare + API token, Supabase project. (Google OAuth + Brevo in step 2.)
1. App skeleton + PWA (manifest, icons, sw.js, install guide screen) + auto deploy.
2. Auth (email OTP via Brevo, Google) + profile + areas seed + optional groups.
3. System UI kit: pop-ups, XP ticker, level-up/rank-up animations, sfx, haptics.
4. Server scoring engine: award_xp, levels, daily cap, combos, crits, ranks, classes + tests.
5. Awakening onboarding → starting ranks, reveal, Class, main goal, Deen opt-in.

**B. Solo game**

6. Daily quests: library, generator, 2-minute starters, penalty, comeback, rank-on-the-line, shields, rest/busy.
7. STR: exercises, programs, logger, muscle ranks + decay, heatmap, progression.
8. INT + DIS: focus timer, reading/study, wake-up check-in, quit streaks.
9. Journal (WIS): verification, weekly + decision journals, delete-all, RLS tests.
10. Deen: prayer times, salah, Quran/hifz, adhkar, tasbeeh, fasting, good deeds, insights, delete-all.
11. Other stats + hidden Balance.
12. Procrastination boss, dungeons, titles (incl. launch titles), chests.
13. Avatar (layered SVG). → **Beta checkpoint 1**

**C. Social + competition**

14. Friends, parties, party streak, vows, block/report.
15. Ladders (friends/area/city/group), around-you ±5, sisters-only.
16. Leagues + seasons, rivals, duels.
17. Feed + reactions, social comparison, competitive pressure.
18. Area wars + group wars, merging, captains, MVP, streak wall.
19. Co-focus raids (Realtime presence).
20. Web push (VAPID, Edge Function, iPhone handling), emergency quests, mute settings.
21. End-of-day recap share card.

**D. Launch**

22. Admin scripts, security review, perf pass, README, TESTING.md, final deploy.
