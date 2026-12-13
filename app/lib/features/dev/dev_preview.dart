import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets/system_dialog.dart';
import '../awakening/presentation/awakening_screen.dart';
import '../deen/data/deen_repository.dart';
import '../deen/presentation/deen_screen.dart';
import '../game/data/game_repository.dart';
import '../journal/presentation/journal_screen.dart';
import '../gym/data/gym_repository.dart';
import '../gym/domain/gym.dart';
import '../journal/data/journal_repository.dart';
import '../game/domain/models.dart';
import '../game/domain/today.dart';
import '../game/presentation/reward_presenter.dart';
import '../home/presentation/home_screen.dart';

/// Dev-only screens with fake data (built only with --dart-define=HS_DEV=true).
/// They never call the database, so UI can be checked without signing in.
void _installFakes() {
  devGameRepository ??= _FakeGameRepository();
  devGymRepository ??= _FakeGymRepository();
  devJournalRepository ??= _FakeJournalRepository();
  devDeenRepository ??= _FakeDeenRepository();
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
