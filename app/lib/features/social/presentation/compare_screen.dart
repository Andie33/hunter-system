import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../data/social_repository.dart';
import 'social_widgets.dart';

final _compareProvider = FutureProvider.family<Comparison, String>((ref, id) => ref.watch(socialRepositoryProvider).compare(id));

/// Side-by-side stat card with a friend (public stats only).
class CompareScreen extends ConsumerWidget {
  const CompareScreen({super.key, required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(_compareProvider(userId));
    return Scaffold(
      appBar: AppBar(title: const Text('COMPARE')),
      body: c.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(errorText(e), style: const TextStyle(color: HsColors.textDim))),
        data: (c) {
          final wins = c.stats.where((s) => s.me > s.them).length;
          final losses = c.stats.where((s) => s.them > s.me).length;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: _Side(player: c.me, label: 'You')),
              const Text('VS', style: TextStyle(fontWeight: FontWeight.w900, color: HsColors.textDim, letterSpacing: 2)),
              Expanded(child: _Side(player: c.them)),
            ]),
            const SizedBox(height: 16),
            Text('This week: You ${c.myWeek} XP · ${c.them.name} ${c.theirWeek} XP',
                textAlign: TextAlign.center, style: const TextStyle(color: HsColors.textDim)),
            const SizedBox(height: 6),
            VersusBar(mine: c.myWeek, theirs: c.theirWeek),
            const SizedBox(height: 16),
            for (final s in c.stats)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(
                    width: 60,
                    child: Text('Lv ${s.me}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: s.me >= s.them ? HsColors.cyan : HsColors.textDim)),
                  ),
                  Expanded(
                    child: Column(children: [
                      Text(s.name, style: const TextStyle(fontSize: 12, color: HsColors.textDim)),
                      const SizedBox(height: 3),
                      VersusBar(mine: s.me, theirs: s.them),
                    ]),
                  ),
                  SizedBox(
                    width: 60,
                    child: Text('Lv ${s.them}',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontWeight: FontWeight.w800, color: s.them > s.me ? HsColors.danger : HsColors.textDim)),
                  ),
                ]),
              ),
            const SizedBox(height: 12),
            Text(
              wins >= losses ? 'You lead in $wins of ${c.stats.length} stats.' : '${c.them.name} leads in $losses stats. Pick one and close the gap.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ]);
        },
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.player, this.label});
  final PlayerCard player;
  final String? label;

  @override
  Widget build(BuildContext context) => Column(children: [
        PlayerAvatar(player: player, size: 72),
        const SizedBox(height: 6),
        if (label != null) Text(label!, style: const TextStyle(fontWeight: FontWeight.w700)) else PlayerName(player: player),
        Text('Lv ${player.level} · ${player.rank}', style: TextStyle(color: rankColor(player.rank), fontSize: 12)),
      ]);
}
