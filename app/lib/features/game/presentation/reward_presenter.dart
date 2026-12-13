import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../../core/widgets/xp_bar.dart';
import '../data/game_repository.dart';
import '../domain/models.dart';

final classNamesProvider = FutureProvider<Map<String, String>>(
  (ref) => ref.watch(gameRepositoryProvider).classNames(),
);

/// Plays the full celebration for an XP award: quest pop-up, then any
/// level-ups, rank-ups and class changes, one after another.
/// Presents several awards one after another (e.g. focus session + the quest it completed).
Future<void> presentRewards(BuildContext context, WidgetRef ref, List<AwardResult> awards) async {
  for (final a in awards) {
    if (!context.mounted) return;
    await presentReward(context, ref, a, questTitle: a.questTitle ?? 'Quest');
  }
}

Future<void> presentReward(BuildContext context, WidgetRef ref, AwardResult r, {required String questTitle}) async {
  final fx = ref.read(feedbackProvider.notifier);
  fx.play(r.crit ? Fx.crit : Fx.quest);

  await showSystemDialog(
    context,
    title: 'QUEST COMPLETE',
    button: 'SHABASH!',
    body: Column(children: [
      Text(questTitle, textAlign: TextAlign.center, style: const TextStyle(color: HsColors.textDim)),
      const SizedBox(height: 14),
      CountUp(
        value: r.awarded,
        from: 0,
        prefix: '+',
        suffix: ' XP',
        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: HsColors.cyan),
      ),
      Text(statNames[r.stat] ?? r.stat, style: const TextStyle(color: HsColors.textDim, letterSpacing: 2)),
      if (r.crit) ...[
        const SizedBox(height: 12),
        const _Tag('CRITICAL HIT!  x2', HsColors.gold),
      ],
      if (r.combo > 1) ...[
        const SizedBox(height: 8),
        _Tag('COMBO x${r.combo}', HsColors.violet),
      ],
      if (r.capped) ...[
        const SizedBox(height: 12),
        const Text('Daily XP limit reached. Kal phir milte hain!',
            textAlign: TextAlign.center, style: TextStyle(color: HsColors.danger)),
      ],
    ]),
  );

  for (final e in r.events) {
    if (!context.mounted) return;
    final stat = statNames[e.stat] ?? e.stat ?? '';
    switch (e.type) {
      case 'stat_level':
        fx.play(Fx.levelup);
        await showLevelUp(context,
            headline: 'LEVEL UP', from: e.from, to: e.to, caption: '$stat reached level ${e.to}');
      case 'stat_rank':
        fx.play(Fx.rankup);
        await showLevelUp(context,
            headline: 'RANK UP',
            from: e.from,
            to: e.to,
            caption: '$stat is now ${e.to}-Rank. Mubarak ho!',
            color: rankColor(e.to));
      case 'title':
        fx.play(Fx.rankup);
        await showSystemDialog(context,
            title: 'TITLE UNLOCKED',
            accent: HsColors.gold,
            body: Column(children: [
              const Text('A new title has been granted.', style: TextStyle(color: HsColors.textDim)),
              const SizedBox(height: 12),
              Text('«${e.to}»', textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: HsColors.gold)),
              const SizedBox(height: 8),
              const Text('Equip it under You > Titles & chests.', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
            ]));
      case 'muscle_rank':
        fx.play(Fx.rankup);
        await showLevelUp(context,
            headline: 'MUSCLE RANK UP',
            from: e.from,
            to: e.to,
            caption: '${e.stat} is now ${e.to}-Rank. Strong!',
            color: rankColor(e.to));
      case 'hunter_level':
        fx.play(Fx.levelup);
        await showLevelUp(context,
            headline: 'HUNTER LEVEL UP', from: e.from, to: e.to, caption: 'You are now level ${e.to}',
            color: HsColors.gold);
      case 'overall_rank':
        fx.play(Fx.rankup);
        await showLevelUp(context,
            headline: 'HUNTER RANK UP',
            from: e.from,
            to: e.to,
            caption: 'You are now a ${e.to}-Rank Hunter!',
            color: rankColor(e.to));
      case 'class_change':
        final names = await ref.read(classNamesProvider.future).catchError((_) => <String, String>{});
        if (!context.mounted) return;
        fx.play(Fx.open);
        await showSystemDialog(context,
            title: 'CLASS CHANGE',
            accent: HsColors.violet,
            body: Column(children: [
              const Text('Your path has shifted.', style: TextStyle(color: HsColors.textDim)),
              const SizedBox(height: 12),
              Text(names[e.to] ?? e.to,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: HsColors.violet)),
            ]));
    }
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.7)),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
      );
}
