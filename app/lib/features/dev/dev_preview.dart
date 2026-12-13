import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets/system_dialog.dart';
import '../awakening/presentation/awakening_screen.dart';
import '../game/domain/models.dart';
import '../game/presentation/reward_presenter.dart';
import '../home/presentation/home_screen.dart';

/// Dev-only screens with fake data (built only with --dart-define=HS_DEV=true).
/// They never call the database, so UI can be checked without signing in.
final devRoutes = [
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
    builder: (_, _) => Scaffold(
      appBar: AppBar(title: const Text('HUNTER SYSTEM', style: TextStyle(letterSpacing: 4, fontSize: 16))),
      body: SafeArea(
        child: HomeBody(
          dashboard: _fakeDashboard,
          onCompleteTutorial: (code) async => _fakeAward(code),
        ),
      ),
    ),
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
