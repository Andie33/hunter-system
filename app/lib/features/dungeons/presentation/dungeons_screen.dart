import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/rank_badge.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../../game/presentation/reward_presenter.dart';
import '../../rewards/data/rewards_repository.dart';
import '../data/dungeons_repository.dart';

Future<void> clearFloor(BuildContext context, WidgetRef ref, Dungeon d) async {
  try {
    final (award, cleared) = await ref.read(dungeonsRepositoryProvider).clearFloor(d.runId!);
    ref.invalidate(dungeonsProvider);
    ref.invalidate(rewardsProvider);
    refreshGame(ref);
    if (!context.mounted) return;
    if (cleared) {
      ref.read(feedbackProvider.notifier).play(Fx.rankup);
      await showSystemDialog(context,
          title: 'DUNGEON CLEARED',
          accent: HsColors.gold,
          button: 'CLAIM',
          body: Text('${d.name}: all ${d.floors} floors.\n\nRare chest added${d.title != null ? ' · title «${d.title}»' : ''}.',
              textAlign: TextAlign.center, style: const TextStyle(height: 1.5)));
    }
    if (context.mounted) await presentReward(context, ref, award, questTitle: award.questTitle ?? d.name);
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Already cleared today.')));
  }
}

class DungeonsScreen extends ConsumerWidget {
  const DungeonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dungeonsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('DUNGEONS')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: TextButton(onPressed: () => ref.invalidate(dungeonsProvider), child: const Text('Retry'))),
        data: (ds) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
            'Multi-day challenges. Clear one floor each day; miss a day and the gate closes. '
            'The last floor is the boss. You can be in 2 dungeons at once.',
            style: TextStyle(color: HsColors.textDim, fontSize: 12, height: 1.4),
          ),
          if (ds.recentFail != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('The gate closed on ${ds.recentFail}. No shame: enter again when ready.',
                  style: const TextStyle(color: HsColors.gold, fontSize: 13)),
            ),
          const SizedBox(height: 12),
          for (final d in ds.list) _DungeonCard(d: d),
        ]),
      ),
    );
  }
}

class _DungeonCard extends ConsumerWidget {
  const _DungeonCard({required this.d});
  final Dungeon d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = d.active ? HsColors.gold : (d.locked ? HsColors.textDim : HsColors.violet);
    return Opacity(
      opacity: d.locked ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HsColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            RankBadge(rank: d.minRank, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text('${d.floors} floors · ${statNames[d.stat] ?? d.stat}${d.clearedBefore ? ' · cleared before' : ''}',
                    style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Text(d.description),
          if (d.active) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: d.floor / d.floors, minHeight: 8, backgroundColor: HsColors.surfaceHigh, color: HsColors.gold),
            ),
            const SizedBox(height: 6),
            Text(d.bossNext ? 'BOSS FLOOR: ${d.bossTask}' : 'Floor ${d.floor + 1}: ${d.dailyTask}',
                style: TextStyle(color: d.bossNext ? HsColors.danger : HsColors.cyan, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(children: [
              TextButton(
                onPressed: () async {
                  await ref.read(dungeonsRepositoryProvider).leave(d.runId!);
                  ref.invalidate(dungeonsProvider);
                },
                child: const Text('Leave', style: TextStyle(color: HsColors.textDim)),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: d.clearedToday ? null : () => clearFloor(context, ref, d),
                child: Text(d.clearedToday ? 'CLEARED TODAY' : 'I DID IT  +${d.bossNext ? d.rewardXp : d.floorXp} XP'),
              ),
            ]),
          ] else ...[
            const SizedBox(height: 6),
            Text('Reward: ${d.rewardXp} XP · rare chest${d.title != null ? ' · title «${d.title}»' : ''}',
                style: const TextStyle(color: HsColors.gold, fontSize: 12)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: d.locked
                    ? null
                    : () async {
                        try {
                          await ref.read(dungeonsRepositoryProvider).enter(d.code);
                          ref.read(feedbackProvider.notifier).play(Fx.open);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('You can be in 2 dungeons at once. Leave or finish one first.')));
                          }
                        }
                        ref.invalidate(dungeonsProvider);
                      },
                child: Text(d.locked ? 'NEEDS ${d.minRank}-RANK' : 'ENTER THE GATE'),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
