import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../settings/presentation/settings_screen.dart';

import '../../app/theme.dart';
import '../../core/widgets/system_dialog.dart';
import '../awakening/presentation/awakening_screen.dart';
import '../deen/data/deen_repository.dart';
import '../deen/presentation/deen_screen.dart';
import '../dungeons/data/dungeons_repository.dart';
import '../dungeons/presentation/dungeons_screen.dart';
import '../rewards/data/rewards_repository.dart';
import '../rewards/presentation/rewards_screens.dart';
import '../tasks/data/tasks_repository.dart';
import '../tasks/presentation/tasks_screen.dart';
import '../game/data/game_repository.dart';
import '../journal/presentation/journal_screen.dart';
import '../gym/data/gym_repository.dart';
import '../gym/domain/gym.dart';
import '../journal/data/journal_repository.dart';
import '../game/domain/models.dart';
import '../game/domain/today.dart';
import '../game/presentation/reward_presenter.dart';
import '../home/presentation/home_screen.dart';
import '../competition/data/competition_repository.dart';
import '../competition/presentation/raid_screen.dart';
import '../social/data/social_repository.dart';
import '../social/presentation/compare_screen.dart';
import '../social/presentation/notifications_screen.dart';

/// Dev-only screens with fake data (built only with --dart-define=HS_DEV=true).
/// They never call the database, so UI can be checked without signing in.
void _installFakes() {
  devGameRepository ??= _FakeGameRepository();
  devGymRepository ??= _FakeGymRepository();
  devJournalRepository ??= _FakeJournalRepository();
  devDeenRepository ??= _FakeDeenRepository();
  devRewardsRepository ??= _FakeRewardsRepository();
  devTasksRepository ??= _FakeTasksRepository();
  devDungeonsRepository ??= _FakeDungeonsRepository();
  devSocialRepository ??= _FakeSocialRepository();
  devCompetitionRepository ??= _FakeCompetitionRepository();
}

final devRoutes = [
  GoRoute(path: '/dev/journal', builder: (_, _) {
    _installFakes();
    return const JournalScreen();
  }),
  GoRoute(path: '/dev/deen', builder: (_, _) {
    _installFakes();
    return const DeenScreen();
  }),
  for (final (path, screen) in [
    ('/dev/rewards', const TitlesChestsScreen()),
    ('/dev/avatar', const AvatarScreen()),
    ('/dev/recap', const RecapScreen()),
    ('/dev/tasks', const TasksScreen()),
    ('/dev/dungeons', const DungeonsScreen()),
    ('/dev/notifications', const NotificationsScreen()),
    ('/dev/raid', const RaidScreen()),
    ('/dev/compare', const CompareScreen(userId: 'b4')),
    ('/dev/settings', const SettingsScreen()),
  ] as List<(String, Widget)>)
    GoRoute(path: path, builder: (_, _) {
      _installFakes();
      return screen;
    }),
  GoRoute(path: '/dev', builder: (_, _) => const _DevMenu()),
  GoRoute(
    path: '/dev/awakening',
    builder: (_, _) => ProviderScope(
      overrides: [classNamesProvider.overrideWith((ref) async => {'forgemaster': 'Forgemaster'})],
      child: AwakeningScreen(
        submitOverride: (a, g, d) async => _fakeAwakening,
        onFinished: () {},
      ),
    ),
  ),
  GoRoute(
    path: '/dev/home',
    builder: (_, _) {
      _installFakes();
      return const HomeScreen();
    },
  ),
];

class _DevMenu extends ConsumerWidget {
  const _DevMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('DEV PREVIEW')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final e in {
            'Awakening flow': () => context.push('/dev/awakening'),
            'Home (fake data)': () => context.push('/dev/home'),
            'Quest reward (crit + combo + level/rank up)': () =>
                presentReward(context, ref, _fakeAward('pushups', crit: true), questTitle: 'Do 5 pushups'),
            'System dialog': () => showSystemDialog(context, body: const Text('Quest Complete! Shabash, +250 XP')),
            'Rank up overlay': () =>
                showLevelUp(context, headline: 'RANK UP', from: 'D', to: 'C', color: rankColor('C')),
          }.entries)
            ListTile(title: Text(e.key), onTap: e.value),
        ]),
      );
}

const _fakeAwakening = AwakeningResult(
  stats: [
    (stat: 'STR', rank: 'C', level: 15), (stat: 'INT', rank: 'D', level: 5), (stat: 'DIS', rank: 'E', level: 2),
    (stat: 'WIS', rank: 'E', level: 1), (stat: 'AGI', rank: 'E', level: 1), (stat: 'VIT', rank: 'D', level: 7),
    (stat: 'CHA', rank: 'E', level: 2), (stat: 'WLT', rank: 'E', level: 1), (stat: 'CRF', rank: 'C', level: 19),
  ],
  hunterLevel: 8,
  overallRank: 'D',
  classCode: 'forgemaster',
);

AwardResult _fakeAward(String code, {bool? crit}) => AwardResult(
      stat: 'STR',
      base: 100,
      awarded: (crit ?? Random().nextBool()) ? 220 : 110,
      crit: crit ?? false,
      combo: 2,
      capped: false,
      dailyXp: 210,
      dailyCap: 1500,
      events: const [
        GameEvent(type: 'stat_level', stat: 'STR', from: '14', to: '15'),
        GameEvent(type: 'stat_rank', stat: 'STR', from: 'D', to: 'C'),
      ],
    );

final _fakeDashboard = Dashboard.fromJson({
  'profile': {
    'display_name': 'Ali Khan', 'username': 'ali_k', 'main_goal': 'Stop procrastinating and doomscrolling',
    'hunter_level': 8, 'overall_rank': 'D', 'total_xp': 30984, 'signup_number': 1,
    'class_name': 'Forgemaster', 'level_xp': 5784, 'level_xp_needed': 7200,
  },
  'stats': [
    for (final s in const [
      ['STR', 'Strength', 15, 'C', 0.2], ['INT', 'Intelligence', 5, 'D', 0.4], ['DIS', 'Discipline', 2, 'E', 0.22],
      ['WIS', 'Wisdom', 1, 'E', 0.0], ['AGI', 'Agility', 1, 'E', 0.1], ['VIT', 'Vitality', 7, 'D', 0.5],
      ['CHA', 'Charisma', 2, 'E', 0.3], ['WLT', 'Wealth', 1, 'E', 0.0], ['CRF', 'Craft', 19, 'C', 0.7],
    ])
      {'code': s[0], 'name': s[1], 'xp': 0, 'level': s[2], 'rank': s[3],
       'level_xp': ((s[4] as double) * 1000).round(), 'level_xp_needed': 1000},
  ],
  'today': {'xp': 210, 'cap': 1500, 'combo': 2},
  'tutorial': [
    {'code': 'water', 'stat': 'VIT', 'xp': 100, 'title': 'Drink a glass of water', 'subtitle': 'Pani ka ek glass piyo. 30 seconds.', 'done': true},
    {'code': 'pushups', 'stat': 'STR', 'xp': 100, 'title': 'Do 5 pushups', 'subtitle': 'Knee pushups count too.', 'done': false},
    {'code': 'desk', 'stat': 'DIS', 'xp': 100, 'title': 'Clear your desk or bed', 'subtitle': '2 minutes. Saaf jagah, saaf dimagh.', 'done': false},
  ],
});

/// In-memory stand-in for the server so the M3 screens can be clicked through.
class _FakeGameRepository implements GameRepository {
  final _quests = <Map<String, dynamic>>[
    {'id': 1, 'kind': 'starter', 'stat': 'DIS', 'title': 'Make your bed', 'subtitle': '2-minute starter.', 'xp': 40, 'verification': 'self', 'target': 1, 'progress': 0, 'status': 'done'},
    {'id': 2, 'kind': 'penalty', 'stat': 'DIS', 'title': 'Penalty: 20 squats', 'subtitle': 'Yesterday was missed. Clear this.', 'xp': 60, 'verification': 'self', 'target': 1, 'progress': 0, 'status': 'open'},
    {'id': 3, 'kind': 'daily', 'stat': 'INT', 'title': 'Focus for 25 minutes', 'subtitle': 'Use the Focus tab.', 'xp': 120, 'verification': 'focus', 'target': 25, 'progress': 10, 'status': 'open'},
    {'id': 4, 'kind': 'daily', 'stat': 'WIS', 'title': 'Read 10 pages', 'subtitle': 'Any book.', 'xp': 90, 'verification': 'reading', 'target': 10, 'progress': 3, 'status': 'open'},
    {'id': 5, 'kind': 'daily', 'stat': 'DIS', 'title': 'Wake up on time', 'subtitle': 'Check in near your wake time.', 'xp': 60, 'verification': 'wakeup', 'target': 1, 'progress': 0, 'status': 'open'},
    {'id': 6, 'kind': 'side', 'stat': 'STR', 'title': '30 pushups', 'subtitle': 'Split into sets.', 'xp': 70, 'verification': 'self', 'target': 1, 'progress': 0, 'status': 'open'},
  ];
  final _habits = <Map<String, dynamic>>[
    {'id': 1, 'name': 'Doomscrolling', 'days': 4, 'best_days': 9, 'claimed_today': false},
  ];
  Map<String, dynamic>? _focus;
  var _wake = '06:30';
  var _stats = ['STR', 'INT', 'DIS'];
  var _shown = false;

  AwardResult _award(String stat, int xp, String title) => AwardResult.fromJson({
        'stat': stat, 'base': xp, 'awarded': xp, 'crit': false, 'combo': 1, 'capped': false,
        'daily_xp': 300, 'daily_cap': 1500, 'events': const [], 'quest_title': title,
      });

  @override
  Future<Dashboard> dashboard() async => _fakeDashboard;

  @override
  Future<Today> today() async {
    final news = _shown ? <Map<String, dynamic>>[] : [{'day': '2026-12-12', 'result': 'missed', 'done': 1, 'quota': 3}];
    _shown = true;
    return Today.fromJson({
      'day': '2026-12-13', 'server_now': DateTime.now().toUtc().toIso8601String(), 'mode': 'normal',
      'busy_until': null, 'rest_available': true, 'quota': 3, 'quests': _quests,
      'streak': {'current': 6, 'best': 12, 'shields': 1, 'missed_in_row': 1},
      'news': {'days': news, 'rank_drops': 0},
      'focus': {'active': _focus, 'minutes_today': 10},
      'reading_pages_today': 3,
      'wake': {'time': _wake, 'checked': false, 'window_open': true, 'window_start': '05:30', 'window_end': '07:00'},
      'habits': _habits, 'focus_stats': _stats, 'balance_unlocked': false,
    });
  }

  @override
  Future<AwardResult> completeQuest(int id) async {
    final q = _quests.firstWhere((q) => q['id'] == id)..['status'] = 'done';
    return _award(q['stat'] as String, q['xp'] as int, q['title'] as String);
  }

  @override
  Future<FocusSession> startFocus(int minutes, String? label) async {
    // Dev: the session "started" long enough ago to finish in 5 seconds.
    final started = DateTime.now().toUtc().subtract(Duration(minutes: minutes) - const Duration(seconds: 5));
    _focus = {'id': 9, 'planned_min': minutes, 'label': label, 'started_at': started.toIso8601String()};
    return FocusSession.fromJson(_focus!);
  }

  @override
  Future<List<AwardResult>> finishFocus(int id) async {
    final m = _focus!['planned_min'] as int;
    _focus = null;
    final q = _quests.firstWhere((q) => q['id'] == 3)..['progress'] = 25;
    q['status'] = 'done';
    return [_award('INT', m * 2, 'Focus session'), _award('INT', 120, 'Focus for 25 minutes')];
  }

  @override
  Future<void> abandonFocus(int id) async => _focus = null;

  @override
  Future<List<AwardResult>> logReading(int pages, String? book) async {
    final q = _quests.firstWhere((q) => q['id'] == 4);
    q['progress'] = (q['progress'] as int) + pages;
    final out = [_award('WIS', pages * 3, 'Reading')];
    if ((q['progress'] as int) >= 10 && q['status'] != 'done') {
      q['status'] = 'done';
      out.add(_award('WIS', 90, 'Read 10 pages'));
    }
    return out;
  }

  @override
  Future<List<AwardResult>> checkInWake() async {
    _quests.firstWhere((q) => q['id'] == 5)['status'] = 'done';
    return [_award('DIS', 60, 'Wake up on time')];
  }

  @override
  Future<void> addHabit(String name) async =>
      _habits.add({'id': _habits.length + 1, 'name': name, 'days': 0, 'best_days': 0, 'claimed_today': false});

  @override
  Future<AwardResult> claimHabit(int id) async {
    final h = _habits.firstWhere((h) => h['id'] == id);
    h['claimed_today'] = true;
    h['days'] = (h['days'] as int) + 1;
    return _award('DIS', 20, h['name'] as String);
  }

  @override
  Future<void> resetHabit(int id) async => _habits.firstWhere((h) => h['id'] == id)['days'] = 0;

  @override
  Future<void> archiveHabit(int id) async => _habits.removeWhere((h) => h['id'] == id);

  @override
  Future<void> setWakeTime(String hhmm) async => _wake = hhmm;

  @override
  Future<void> setFocusStats(List<String> stats) async => _stats = stats;

  @override
  Future<AwardResult> completeTutorial(String code) async => _fakeAward(code);

  @override
  Future<Map<String, String>> classNames() async => {'forgemaster': 'Forgemaster'};

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeGymRepository implements GymRepository {
  final _workouts = <RecentWorkout>[
    const RecentWorkout(day: '2026-12-12', title: 'Push', sets: 16, volume: 4200, minutes: 55),
  ];

  @override
  Future<Gym> gym() async => Gym(
        muscles: const [
          MuscleRank(code: 'chest', name: 'Chest', rank: 'C', score: 0.6, lastTrained: '2026-12-12', sets28d: 24),
          MuscleRank(code: 'back', name: 'Back', rank: 'D', score: 0.45, lastTrained: '2026-12-10', sets28d: 18),
          MuscleRank(code: 'shoulders', name: 'Shoulders', rank: 'B', score: 0.85, lastTrained: '2026-12-12', sets28d: 20),
          MuscleRank(code: 'arms', name: 'Arms', rank: 'C', score: 0.62, lastTrained: '2026-12-12', sets28d: 22),
          MuscleRank(code: 'core', name: 'Core', rank: 'E', score: 0.2, lastTrained: null, sets28d: 0),
          MuscleRank(code: 'quads', name: 'Quads', rank: 'D', score: 0.5, lastTrained: '2026-11-10', sets28d: 0),
          MuscleRank(code: 'hamstrings', name: 'Hamstrings & Glutes', rank: 'E', score: 0.3, lastTrained: '2026-11-10', sets28d: 0),
          MuscleRank(code: 'calves', name: 'Calves', rank: 'A', score: 1.1, lastTrained: '2026-12-11', sets28d: 12),
        ],
        bodyWeight: 72.5,
        programCode: 'ppl',
        programName: 'Push / Pull / Legs',
        nextDayIndex: 1,
        nextDayName: 'Pull',
        recent: _workouts,
        weekSets: 16,
        workoutsToday: 0,
      );

  @override
  Future<List<Exercise>> exercises() async => const [
        Exercise(code: 'deadlift', name: 'Deadlift', muscle: 'back', secondary: [], equipment: 'barbell', bodyweight: false),
        Exercise(code: 'pullup', name: 'Pull-up', muscle: 'back', secondary: [], equipment: 'bodyweight', bodyweight: true),
        Exercise(code: 'seated_row', name: 'Seated Cable Row', muscle: 'back', secondary: [], equipment: 'cable', bodyweight: false),
        Exercise(code: 'db_curl', name: 'Dumbbell Curl (per hand)', muscle: 'arms', secondary: [], equipment: 'dumbbell', bodyweight: false),
      ];

  @override
  Future<List<Program>> programs() async => const [
        Program(code: 'ppl', name: 'Push / Pull / Legs', description: '3 to 6 days a week.', daysPerWeek: 6, days: [
          ProgramDay(index: 0, name: 'Push', exercises: []),
          ProgramDay(index: 1, name: 'Pull', exercises: [
            PlannedExercise(exercise: 'deadlift', sets: 3, repsLow: 5, repsHigh: 5),
            PlannedExercise(exercise: 'pullup', sets: 3, repsLow: 5, repsHigh: 10),
          ]),
        ]),
      ];

  @override
  Future<List<(int, double)>> lastSets(String code) async => code == 'deadlift' ? [(5, 100.0), (5, 100.0), (5, 100.0)] : [(8, 0.0)];

  @override
  Future<WorkoutResult> logWorkout({required List<({String exercise, int reps, double weight})> sets, required int minutes,
      String? programCode, int? dayIndex, String? title}) async {
    _workouts.insert(0, RecentWorkout(day: '2026-12-13', title: title ?? 'Workout', sets: sets.length, volume: 0, minutes: minutes));
    return WorkoutResult(awards: [
      AwardResult.fromJson({
        'stat': 'STR', 'base': 80, 'awarded': 80, 'crit': false, 'combo': 1, 'capped': false, 'daily_xp': 380,
        'daily_cap': 1500, 'quest_title': title ?? 'Workout',
        'events': [{'type': 'muscle_rank', 'stat': 'Back', 'from': 'D', 'to': 'C'}],
      }),
    ], prs: ['Deadlift']);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeJournalRepository implements JournalRepository {
  final _entries = <JournalEntry>[
    const JournalEntry(id: 1, day: '2026-12-12', kind: 'guided', body: '', words: 42, verified: true,
        answers: {'win': 'Finished the report early', 'lesson': 'Starting is the hardest part', 'focus': 'Gym at 6'}),
  ];

  @override
  Future<List<JournalEntry>> entries() async => _entries;

  @override
  Future<JournalSubmit> submit({required String kind, required String body, required Map<String, String> answers,
      required int typingSeconds, required int pastedChars, String? title, DateTime? reviewOn}) async {
    final words = '$body ${answers.values.join(' ')}'.trim().split(RegExp(r'\s+')).length;
    final ok = words >= 50 && pastedChars < 10;
    _entries.insert(0, JournalEntry(id: _entries.length + 1, day: '2026-12-13', kind: kind, body: body, answers: answers,
        words: words, verified: ok));
    return JournalSubmit(
      verified: ok,
      reason: ok ? null : 'Write at least 50 words to earn XP.',
      awards: ok
          ? [AwardResult.fromJson({'stat': 'WIS', 'base': 60, 'awarded': 60, 'crit': false, 'combo': 1, 'capped': false,
              'daily_xp': 440, 'daily_cap': 1500, 'events': const [], 'quest_title': 'Journal entry'})]
          : const [],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeDeenRepository implements DeenRepository {
  @override
  Future<bool> enabled() async => true;

  @override
  Future<DeenData> load() async => DeenData(
        madhab: 'hanafi', lat: 33.6844, lng: 73.0479, place: 'Islamabad',
        salah: {pktDay(): {'fajr': ('on_time', true), 'dhuhr': ('late', false)}},
        adhkar: (morning: true, evening: false),
        tasbeeh: const {'SubhanAllah': 12},
        quranPagesTotal: 250, quranPagesMonth: 40, quranToday: 4,
        hifz: const [{'id': 1, 'surah': 67, 'ayah_from': 1, 'ayah_to': 15, 'status': 'learning'}],
        fasts: const {}, deeds: const [],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

AwardResult _xp(String stat, int xp, String title, [List<Map<String, dynamic>> events = const []]) => AwardResult.fromJson({
      'stat': stat, 'base': xp, 'awarded': xp, 'crit': false, 'combo': 1, 'capped': false, 'daily_xp': 500,
      'daily_cap': 1500, 'events': events, 'quest_title': title,
    });

class _FakeRewardsRepository implements RewardsRepository {
  final _chests = [const ChestInfo(id: 1, rarity: 'common', source: 'day'), const ChestInfo(id: 2, rarity: 'epic', source: 'boss')];
  var _avatar = <String, String>{'skin': 'skin_2', 'hair': 'hair_short', 'beard': 'beard_short', 'outfit': 'out_kurta',
      'outfit_color': 'oc_white', 'headwear': 'hw_topi', 'frame': 'frame_founder', 'background': 'bg_hills'};
  String? _equipped = 'founding_hunter';

  @override
  Future<Rewards> rewards() async => Rewards(
        chests: _chests,
        titles: [
          TitleInfo(code: 'founding_hunter', name: 'Founding Hunter', description: 'Here from the very start.', mult: 1.02,
              earned: true, equipped: _equipped == 'founding_hunter'),
          TitleInfo(code: 'delay_slayer', name: 'Delay Slayer', description: 'Defeat your first procrastination boss.',
              mult: 1.03, stat: 'DIS', earned: true, equipped: _equipped == 'delay_slayer'),
          const TitleInfo(code: 'iron_will', name: 'Iron Will', description: 'Reach a 30-day streak.', mult: 1.05, stat: 'DIS',
              earned: false, equipped: false),
        ],
        cosmetics: const [
          Cosmetic(code: 'out_tshirt', slot: 'outfit', name: 'T-shirt', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'out_kurta', slot: 'outfit', name: 'Kurta', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'out_shalwar', slot: 'outfit', name: 'Shalwar kameez', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'out_abaya', slot: 'outfit', name: 'Abaya', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'out_hoodie', slot: 'outfit', name: 'Hoodie', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'out_coat', slot: 'outfit', name: 'Hunter coat', rarity: 'rare', minRank: 'C', owned: true),
          Cosmetic(code: 'out_armor', slot: 'outfit', name: 'Shadow armour', rarity: 'epic', minRank: 'B', owned: false),
          Cosmetic(code: 'hw_none', slot: 'headwear', name: 'None', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'hw_topi', slot: 'headwear', name: 'Topi', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'hw_hijab', slot: 'headwear', name: 'Hijab', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'hw_cap', slot: 'headwear', name: 'Cap', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'oc_white', slot: 'outfit_color', name: 'White', rarity: 'basic', minRank: 'E', owned: true),
          Cosmetic(code: 'oc_teal', slot: 'outfit_color', name: 'Teal', rarity: 'common', minRank: 'E', owned: true),
          Cosmetic(code: 'oc_violet', slot: 'outfit_color', name: 'Violet', rarity: 'epic', minRank: 'D', owned: false),
        ],
        avatar: _avatar,
        rank: 'D',
      );

  @override
  Future<ChestReward> openChest(int id) async {
    _chests.removeWhere((c) => c.id == id);
    return const ChestReward(cosmetic: 'Frost aura', rarity: 'rare', slot: 'aura');
  }

  @override
  Future<void> equipTitle(String? code) async => _equipped = code;
  @override
  Future<void> saveAvatar(Map<String, String> config) async => _avatar = config;
  @override
  Future<Map<String, dynamic>> recap() async => {
        'day': '2026-12-13', 'xp': 640, 'by_stat': {'STR': 210, 'INT': 250, 'DIS': 180},
        'quests': ['Make your bed', 'Focus for 25 minutes', 'Read 10 pages'], 'bosses': ['Clean the garage'],
        'tasks_done': 2, 'focus_min': 50, 'pages': 12, 'workouts': 1, 'prs': 1, 'floors': 1, 'streak': 7,
        'profile': {'name': 'Ali Khan', 'username': 'ali_k', 'level': 8, 'rank': 'D', 'class': 'Forgemaster', 'title': 'Founding Hunter'},
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeTasksRepository implements TasksRepository {
  @override
  Future<List<TaskItem>> tasks() async => const [
        TaskItem(id: 1, title: 'Submit the scholarship form', dueDay: '2026-12-13', postpones: 5, isBoss: true, hp: 85,
            maxHp: 130, bossDays: 2, subtasks: [
              Subtask(id: 1, title: 'Find the transcript', done: true),
              Subtask(id: 2, title: 'Write the essay intro', done: false),
            ]),
        TaskItem(id: 2, title: 'Call the bank', dueDay: '2026-12-13', postpones: 2, isBoss: false, hp: 0, maxHp: 0, bossDays: 0, subtasks: []),
        TaskItem(id: 3, title: 'Buy groceries', dueDay: '2026-12-14', postpones: 0, isBoss: false, hp: 0, maxHp: 0, bossDays: 0, subtasks: []),
      ];

  @override
  Future<HitResult> completeStep(int id) async => HitResult(damage: 43, crit: false, award: _xp('DIS', 10, 'step'));
  @override
  Future<(AwardResult?, bool)> complete(int id) async => (_xp('DIS', 165, 'Boss defeated'), id == 1);
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeDungeonsRepository implements DungeonsRepository {
  @override
  Future<Dungeons> dungeons() async => Dungeons(list: [
        Dungeon.fromJson(const {'code': 'phone_free', 'name': 'Phone-free Evenings', 'description': '5 evenings with no phone after 10 pm.',
            'stat': 'DIS', 'floors': 5, 'daily_task': 'Phone away from 10 pm until morning.', 'boss_task': 'Final night: phone outside the bedroom.',
            'floor_xp': 45, 'reward_xp': 250, 'title': 'Unplugged', 'min_rank': 'E', 'locked': false, 'cleared_before': false,
            'run': {'id': 1, 'floor': 2, 'started_day': '2026-12-11', 'cleared_today': false}}),
        Dungeon.fromJson(const {'code': 'no_sugar', 'name': 'No-Sugar Hollow', 'description': '7 days without added sugar or sweets.',
            'stat': 'VIT', 'floors': 7, 'daily_task': 'No sweets today.', 'boss_task': 'Cook one healthy meal.', 'floor_xp': 40,
            'reward_xp': 300, 'title': 'Sweet Tooth Slayer', 'min_rank': 'E', 'locked': false, 'cleared_before': true, 'run': null}),
        Dungeon.fromJson(const {'code': 'coding_30', 'name': 'Coding Spire', 'description': '30 days of building something.',
            'stat': 'CRF', 'floors': 30, 'daily_task': 'Build for 30 minutes.', 'boss_task': 'Ship it.', 'floor_xp': 35,
            'reward_xp': 1000, 'title': 'Code Monk', 'min_rank': 'C', 'locked': true, 'cleared_before': false, 'run': null}),
      ]);

  @override
  Future<(AwardResult, bool)> clearFloor(int run) async => (_xp('DIS', 45, 'Phone-free Evenings · Floor 3'), false);
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

Map<String, dynamic> _card(String id, String user, String name, int lv, String rank, {bool bot = true, int idle = 0, Map<String, String>? av}) => {
      'id': id, 'username': user, 'name': name, 'is_bot': bot, 'level': lv, 'rank': rank, 'total_xp': lv * 900,
      'class': 'Forgemaster', 'inactive_days': idle, 'area': 'H-12',
      'avatar': av ?? {'skin': 'skin_3', 'hair': 'hair_short', 'outfit': 'out_tee', 'outfit_color': 'oc_navy'},
    };

final _me = _card('me', 'ali_k', 'Ali Khan', 8, 'D', bot: false);
final _bots = [
  _card('b1', 'iron_hamza', 'Hamza R.', 9, 'D'),
  _card('b2', 'ayesha_reads', 'Ayesha K.', 11, 'D', av: {'skin': 'skin_2', 'hair': 'hair_long', 'headwear': 'hw_hijab', 'outfit_color': 'oc_teal'}),
  _card('b3', 'bilal_onoff', 'Bilal', 4, 'E', idle: 4),
  _card('b4', 'zara_rival', 'Zara M.', 8, 'D'),
];

class _FakeSocialRepository implements SocialRepository {
  @override
  Future<List<FeedEvent>> feed() async => [
        for (final (i, (who, kind, payload, mins)) in [
          (_bots[3], 'pr', {'exercise': 'Bench Press', 'e1rm': 72.5}, 12),
          (_me, 'streak', {'days': 7}, 50),
          (_bots[1], 'title', {'name': 'Bookworm'}, 180),
          (_bots[0], 'overall_rank', {'from': 'E', 'to': 'D'}, 600),
          (_bots[1], 'vow_kept', {'text': 'No phone in bed', 'days': 7}, 1500),
          (_bots[2], 'vow_broken', {'text': 'Gym 5 days'}, 3000),
        ].indexed)
          FeedEvent.fromJson({
            'id': i, 'kind': kind, 'payload': payload, 'mine': who == _me, 'player': who,
            'at': DateTime.now().subtract(Duration(minutes: mins)).toIso8601String(),
            'reactions': i == 0 ? {'fire': 2, 'strong': 1} : {}, 'my_reaction': i == 0 ? 'fire' : null,
          }),
      ];

  @override
  Future<FriendsBoard> board() async => FriendsBoard.fromJson({
        'board': [
          {..._bots[1], 'week_xp': 2140, 'streak': 23, 'quests_done': 3, 'quests_total': 3},
          {..._bots[3], 'week_xp': 1320, 'streak': 6, 'quests_done': 2, 'quests_total': 3},
          {..._me, 'me': true, 'week_xp': 1290, 'streak': 7, 'quests_done': 1, 'quests_total': 3},
          {..._bots[0], 'week_xp': 980, 'streak': 12, 'quests_done': 0, 'quests_total': 3},
          {..._bots[2], 'week_xp': 120, 'streak': 0, 'quests_done': 0, 'quests_total': 3},
        ],
        'requests': [_card('h1', 'saad_99', 'Saad', 3, 'E', bot: false)],
      });

  @override
  Future<Rival?> rival() async => Rival(player: PlayerCard.fromJson(_bots[3]), myWeek: 1290, theirWeek: 1320);

  @override
  Future<List<Duel>> duels() async => [
        Duel.fromJson({'id': 1, 'days': 3, 'status': 'active', 'incoming': false, 'opponent': _bots[0], 'my_xp': 640, 'their_xp': 510,
            'won': false, 'draw': false, 'ends_at': DateTime.now().add(const Duration(hours: 30)).toIso8601String()}),
      ];

  @override
  Future<Party?> party() async => Party.fromJson({
        'name': 'Night Owls', 'streak': 4,
        'members': [
          {..._me, 'quests_done': 1, 'cleared_today': false},
          {..._bots[1], 'quests_done': 3, 'cleared_today': true},
          {..._bots[3], 'quests_done': 2, 'cleared_today': false},
        ],
        'vows': [
          {'id': 1, 'text': 'No phone in bed', 'days': 7, 'status': 'active', 'mine': true, 'owner': 'Ali Khan', 'done': 3, 'checked_today': false},
          {'id': 2, 'text': 'Read 10 pages daily', 'days': 14, 'status': 'active', 'mine': false, 'owner': 'Ayesha K.', 'done': 9, 'checked_today': true},
          {'id': 3, 'text': 'Gym 5 days', 'days': 7, 'status': 'broken', 'mine': false, 'owner': 'Bilal', 'done': 2, 'checked_today': false},
        ],
      });

  @override
  Future<List<PlayerCard>> search(String q) async =>
      [for (final b in _bots) PlayerCard.fromJson({...b, 'friend_status': b == _bots[2] ? null : 'friends'})];

  @override
  Future<Comparison> compare(String id) async => Comparison.fromJson({
        'me': _me, 'them': _bots[3], 'week': {'me': 1290, 'them': 1320},
        'stats': [
          for (final s in const [['STR', 'Strength', 15, 9], ['INT', 'Intelligence', 5, 8], ['DIS', 'Discipline', 2, 6],
                                 ['WIS', 'Wisdom', 1, 4], ['VIT', 'Vitality', 7, 7], ['CRF', 'Craft', 19, 3]])
            {'code': s[0], 'name': s[1], 'me': s[2], 'them': s[3], 'me_rank': 'D', 'them_rank': 'D'},
        ],
      });

  @override
  Future<List<AppNotification>> notifications() async => [
        AppNotification(id: 1, kind: 'rival', title: 'Zara M. just passed you', body: 'Only 30 XP between you this week.',
            at: DateTime.now().subtract(const Duration(minutes: 20)), read: false),
        AppNotification(id: 2, kind: 'friend', title: 'New friend request', body: 'Saad wants to be friends.',
            at: DateTime.now().subtract(const Duration(hours: 3)), read: true),
      ];

  @override
  Future<bool> comparisonAlerts() async => true;

  @override
  Future<String> sendRequest(String id) async => 'accepted';

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeCompetitionRepository implements CompetitionRepository {
  @override
  Future<League> league() async => League.fromJson({
        'tier': 2, 'tier_name': 'Silver', 'season': 'Season 1', 'season_week': 1, 'season_weeks': 6,
        'week_ends': DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10), 'zone_size': 1,
        'last_week': null,
        'members': [
          {..._bots[1], 'points': 2140, 'place': 1, 'zone': 'up', 'me': false},
          {..._bots[3], 'points': 1320, 'place': 2, 'me': false},
          {..._me, 'points': 1290, 'place': 3, 'me': true},
          {..._bots[0], 'points': 980, 'place': 4, 'zone': 'down', 'me': false},
        ],
      });

  @override
  Future<Ladder> ladder(String scope, String period) async => Ladder.fromJson({
        'scope_name': scope == 'area' ? 'H-12' : 'Islamabad', 'count': scope == 'area' ? 2 : 5, 'place': 2, 'points': 1290,
        'arrow': -1, 'top_percent': scope == 'area' ? 100 : 40, 'next': {'name': 'Zara M.', 'gap': 31},
        'passed_me': ['Zara M.'],
        'rows': [
          {..._bots[3], 'place': 1, 'points': 1320, 'arrow': 1, 'me': false},
          {..._me, 'place': 2, 'points': 1290, 'arrow': -1, 'me': true},
          if (scope == 'city') ...[
            {..._bots[0], 'place': 3, 'points': 980, 'arrow': 0, 'me': false},
            {..._bots[2], 'place': 4, 'points': 120, 'arrow': 0, 'me': false},
          ],
        ],
      });

  @override
  Future<AreaWar?> war() async => AreaWar.fromJson({
        'days_left': 18, 'my_area': 'H-12', 'my_points': 1290, 'last_winner': 'G-9',
        'standings': [
          {'area': 'G-9', 'points': 6100, 'members': 1, 'place': 1, 'mine': false},
          {'area': 'H-12', 'points': 2610, 'members': 2, 'place': 2, 'mine': true},
          {'area': 'F-10', 'points': 2300, 'members': 1, 'place': 3, 'mine': false},
          {'area': 'I-8', 'points': 400, 'members': 1, 'place': 4, 'mine': false},
        ],
        'mvp': _bots[3], 'captain': _me,
        'stat_kings': [
          {'stat': 'STR', 'name': 'Ali Khan', 'me': true, 'is_bot': false},
          {'stat': 'INT', 'name': 'Zara M.', 'me': false, 'is_bot': true},
          {'stat': 'DIS', 'name': 'Zara M.', 'me': false, 'is_bot': true},
        ],
      });

  @override
  Future<Map<String, dynamic>> comparison() async => {
        'week': 1290, 'last_week_same_point': 1100, 'month': 5200, 'prev_month': 4100, 'peers': 3, 'peer_percent_beaten': 67,
        'peer_label': 'D-Rank, 25-34, H-12', 'area_name': 'H-12', 'area_trained_today': 2, 'city_focused_today': 3, 'city_cleared_today': 2,
      };

  @override
  Future<Raid?> raid() async => Raid.fromJson({
        'id': 1, 'minutes': 25, 'status': 'active', 'host': true, 'invites': false,
        'server_now': DateTime.now().toUtc().toIso8601String(),
        'ends_at': DateTime.now().toUtc().add(const Duration(minutes: 17, seconds: 42)).toIso8601String(),
        'members': [{..._me, 'joined': true}, {..._bots[1], 'joined': true}, {..._bots[3], 'joined': true}],
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}
