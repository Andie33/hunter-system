# Build prompt: Hunter System — web prototype (PWA)


I want to build a **web prototype (installable PWA)** of a gamified self-improvement app called **Hunter System** (working name). It turns real life into an RPG: a "System" gives daily quests, real actions raise stats, and players climb E→S ranks against friends and others in their area of the city. The goal of the app is to pull people away from procrastination and doomscrolling by making real accomplishments feel like a game.

This prototype is for **testing with the general public in Islamabad, Pakistan** (Muslim audience; anyone can join, not just students) before we build the full native iOS/Android app. It must be free to host, work well on phone browsers, and be installable to the home screen.

## How I want you to work

1. **Plan first.** Before writing code, read this whole prompt, then propose the folder structure, database schema and a numbered build plan. Wait for my OK.
2. **Build one step at a time.** After each step, tell me exactly how to run and test it on my phone, then wait for me to confirm before moving on.
3. **Keep a `CLAUDE.md`** in the repo root with the project summary, stack, conventions, and current progress, and update it as we go.
4. **Explain simply.** I'm building this mostly by "vibe coding", so explain setup steps (accounts, keys, commands) clearly.
5. **Security matters.** All XP and rank calculations happen server-side. Private data (journal, Deen) must be locked down with row-level security. Review these parts carefully.

## Tech stack

- **Frontend:** Flutter (web target, built as a PWA). We'll reuse this code for the native app later, so structure it cleanly (feature folders, state management with Riverpod).
- **Backend:** Supabase (free tier): auth, Postgres, row-level security (RLS), Edge Functions / Postgres functions for scoring, Realtime for leaderboards and feed.
- **Hosting:** a free static host (Vercel, Netlify, Cloudflare Pages or Firebase Hosting). Pick one and set up deploys.
- **Prayer times:** calculated client-side with the `adhan` Dart package (works offline). Defaults: Karachi calculation method, Hanafi Asr; user can switch.
- **PWA:** manifest, icons, service worker, offline caching of the app shell, clear "Add to Home Screen" instructions screen for iPhone and Android.

## Design and feel

- Dark, game-like UI with glowing "System" pop-ups, XP bars and level-up animations. Must feel rewarding: haptics where supported (`navigator.vibrate`), sound effects (toggleable), XP counters ticking up, short level-up and rank-up animations.
- **Original identity only.** Do not use any anime names, characters, art, logos or copied UI. Use placeholder art I can replace later.
- System messages mix English and Roman Urdu, e.g. "Quest Complete! Shabash, +250 XP".
- Mobile-first, fast on budget Android phones; keep bundle size and animations light.

## Features in scope for the prototype

### 1. Auth and onboarding
- Open sign-up for anyone: **email (magic link/OTP) and Google sign-in**. No university email required.
- Profile: display name, age range, gender (for optional sisters-only boards), city (Islamabad for now; store city so other cities can be added later), and **area/sector** (e.g. F-6, F-7, F-8, F-10, F-11, G-6 to G-13, E-7, E-11, I-8, I-10, H-8, H-12, D-12, B-17, DHA, Bahria Town, Gulberg, PWD, other). The area list lives in one config/seed table so it's easy to edit.
- **Optional groups:** users can optionally join a university, workplace, or gym group by name (e.g. NUST, FAST, Comsats, any office). Not required, and nothing is verified in the prototype.
- **Awakening onboarding:** a short assessment (pushups max, reading habits, sleep, screen-time estimate, study hours, journaling habit) that sets a starting rank in each stat, ending with a dramatic System reveal and a starting **Class** based on the top two stats.
- Ask whether to enable the private **Deen** tracker (off by default).
- Players pick a main goal ("why I started"); the System reminds them of it later.

### 2. Core loop
- **Daily quests** generated from the player's chosen stats (start with a rule-based generator plus a quest library; AI generation can come later).
- **XP, levels, stat points**; overall Hunter Level from public stats only.
- **Ranks E, D, C, B, A, S** per stat, per sub-stat and overall, based on consistency over time.
- **Classes** from top two stats (e.g. STR+DIS = Warlord, INT+CRF = Artificer, AGI+WIS = Monk, INT+WIS = Sage).
- **Penalty quest** the next day if daily quests are missed (never for Deen).
- **Rank on the line (always on):** missing 3 days in a row drops a tier on ladders. Streak shields (earned), rest days and an Exam/Busy mode toggle protect genuine breaks.
- **Witnessed vows (always on):** declare a challenge to your party; party members are notified if it's broken.
- **Surprise emergency quests:** optional setting, off by default.
- **Daily XP cap** to stop farming.
- **Dungeons:** multi-day challenges (e.g. 7-day no-sugar, 30-day coding streak) with floors and a boss day.
- **Titles:** unlockable badges with small XP multipliers.
- **Launch titles:** the first 1,000 sign-ups get permanent "First Awakened" and "Founding Hunter" titles plus a profile frame.

### 3. Stats in the prototype
- **STR (gym):** per-muscle ranks (Chest, Back, Shoulders, Arms, Core, Quads, Hamstrings/Glutes, Calves). Exercise library (seed ~60 common exercises with primary/secondary muscles and equipment), workout logging (sets, reps, weight), estimated 1RM vs bodyweight standards + weekly volume + consistency, slow rank decay, front/back body heatmap. Built-in programs (beginner full body, push/pull/legs, upper/lower, home/bodyweight) that feed daily quests; auto-progression suggestions; warm-up prompts and a "too heavy?" option.
- **INT:** in-app focus timer (Pomodoro), study sessions, reading log (pages/books), courses.
- **DIS:** wake-up quest (check in within a window), focus blocks, quit streaks (self-reported in the prototype).
- **WIS:** in-app journal (below), weekly review, decision journal, patience challenges.
- **AGI, VIT, CHA, WLT, CRF:** basic self-reported quests only in the prototype (lower ladder weight), so the structure is ready for later.
- **Hidden Balance stat** unlocks when all public stats reach C-rank.

### 4. In-app journal (WIS)
- Typed entries in Urdu, Roman Urdu or English; free writing or guided prompts (win, lesson, tomorrow's focus).
- Auto-verification: counts when it meets a minimum length (~50 words), answers prompts, and shows real typing time (not a paste).
- Entries are **private**: RLS so only the owner can read them; only "entry completed" earns WIS, never content. Delete-all button.

### 5. Private Deen stat (optional)
- Salah tracker (5 prayers, on time, jamaat, qaza) with local prayer times, Quran pages/juz/khatam and hifz tracker, morning/evening adhkar checklist, tasbeeh counter, fasting log, private sadaqah/good-deeds log (no amounts), private insights.
- **Fully private:** never on profiles, leaderboards, feeds or comparisons; doesn't affect level, class or rank; no penalty quests; supportive tone. Separate tables with strict RLS; excluded from analytics. Delete-all button.

### 6. Anti-procrastination features (web-feasible)
- **Procrastination boss:** a task postponed 3+ times becomes a boss that grows stronger daily; finishing subtasks deals damage; big reward on defeat.
- **Two-minute starter quests** for breaking inertia.
- **Co-focus raids:** friends start a focus session together; if anyone leaves early, the party loses the loot (in the prototype, leaving the tab/app counts as leaving).
- **Combos** for back-to-back quests (x2, x3), **critical hits** (random double XP), progress bars that always show the next reward, **free reward chests** (cosmetic drops, earned only, never sold).
- **End-of-day recap** ("Today you defeated: ...") as a shareable image card.
- **Comeback quest** after inactivity, no shame.

### 7. Competition and social (Islamabad public)
- **Ladders:** friends (weekly), area/sector, Islamabad city, and optional group ladders (university, workplace, gym) for users who joined one.
- **Area wars:** monthly sector-vs-sector battles (F-7 vs G-9 vs E-11...) by total XP, with badges for every member of the winning area. Areas with too few players merge with neighbouring sectors until they grow.
- **Group wars (optional):** groups with enough members can battle each other too.
- **Leagues of ~50 players** within a rank, weekly promotion/demotion; seasons of 4–8 weeks.
- **Friends** (username search + invite link), **weekly friends board**, **auto-matched weekly rival**, **duels** (3 or 7 days).
- **Feed of real wins** (rank-ups, PRs, boss kills, area war updates) with reactions; ends with "You're all caught up. Your quests are waiting." No infinite scroll.
- **Social comparison:** "people like you" percentiles (same area, age range and rank), near-miss alerts, "who passed you" digest, leaderboard around you (±5), live social proof ("214 people in F-7 trained today"), percentile badges, stat-card compare with friends, weekly area MVP, top-player benchmarks, area contribution %, you vs past you. Every comparison shows a next step. No body/physique comparisons between people. Comparison alerts can be muted.
- **Competitive pressure:** rank arrows, friends' quest ring, weekly league result, live race events, area streak wall, rank-locked lounges/cosmetics, promotion/relegation labels, dethrone challenges for title holders (e.g. #1 STR in F-7), dusty avatar when inactive, area captains, demotion-zone names (bottom 10 of a league see each other). All stay inside small groups (league, friends, area, group).
- **Accountability parties** of 3–5 with a party streak.
- Optional **sisters-only mode**: separate boards, feeds and guild visibility.

### 8. Avatar (simple 2D for now)
- Layered 2D avatar (SVG/PNG layers) saved as JSON: body, skin tone, face, hair and colour, beard, clothing including hijab, shalwar kameez, kurta, topi, plus rank-based gear and stat auras. Placeholder art is fine.

### 9. Notifications
- Web push for quests, rival alerts, near-miss alerts and vows (works on Android browsers and on iPhone only after Add to Home Screen; handle both cases gracefully).

## Out of scope for the web prototype (native app later)
Do **not** build these now, but design the data model so they can be added:
- Scroll gate / app blocking (needs native Screen Time and usage access).
- Background location check-ins (30-minute dwell at gyms, libraries, classes) and the Hunter Map. In the prototype, gym/library sessions are self-reported with lower ladder weight.
- Health data (Apple Health / Health Connect), widgets, smartwatch support.
- Payments, premium tier, AI coach.

## Data and security requirements
- Postgres tables for users/profiles, stats and sub-stat ranks, quests and quest logs, an append-only `xp_logs` audit table, exercises, workout logs, muscle ranks, programs, dungeons, titles, seasons, leagues, cities, areas, groups, friendships, rivals, duels, parties, vows, feed events, reactions, avatar cosmetics and inventory.
- Separate `journal_*` and `deen_*` tables with owner-only RLS; never joined into public views.
- All scoring, ranks, league placement and leaderboards computed server-side (Postgres functions or Edge Functions). The client can never write XP or ranks directly.
- Seed data: exercises, quest library, Islamabad areas/sectors, titles, a few dungeons.
- Basic admin view (or SQL scripts) for me to manage seasons, areas, cities and groups.

## Deliverables
- Working PWA deployed to a free host with a shareable link.
- `CLAUDE.md` and a `README.md` with setup, environment variables, deploy steps, and how testers install it on iPhone and Android.
- A short testing checklist I can give to beta testers.

Start by reading this, then give me your proposed plan, schema and folder structure before writing any code.
