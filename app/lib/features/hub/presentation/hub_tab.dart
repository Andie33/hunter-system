import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../deen/data/deen_repository.dart';
import '../../game/data/game_repository.dart';
import '../../rewards/data/rewards_repository.dart';
import '../../rewards/presentation/avatar_view.dart';

/// "You" tab: avatar, rewards and everything personal that is not a daily action.
class HubTab extends ConsumerWidget {
  const HubTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deen = ref.watch(deenEnabledProvider).value ?? false;
    final rewards = ref.watch(rewardsProvider).value;
    final dash = ref.watch(dashboardProvider).value;
    final chests = rewards?.chests.length ?? 0;
    final tiles = <(IconData, String, String, String, Color)>[
      (Icons.inventory_2_outlined, chests > 0 ? 'Titles & chests ($chests to open)' : 'Titles & chests',
          'Equip a title for bonus XP.', '/rewards', chests > 0 ? HsColors.gold : HsColors.cyan),
      (Icons.castle_outlined, 'Dungeons', 'Multi-day challenges with a boss floor.', '/dungeons', HsColors.violet),
      (Icons.checklist, 'Tasks & bosses', 'Postponed tasks become bosses.', '/tasks', HsColors.danger),
      (Icons.ios_share, 'Day recap', 'Your day as a shareable card.', '/recap', HsColors.cyan),
      (Icons.edit_note, 'Journal', 'Private writing. Earns Wisdom.', '/journal', HsColors.violet),
      (Icons.shield_outlined, 'Quit streaks', 'Days clean from bad habits.', '/habits', HsColors.violet),
      if (deen) (Icons.mosque_outlined, 'Deen', 'Private. Salah, Quran, adhkar.', '/deen', const Color(0xFF5BD68A)),
      (Icons.settings_outlined, 'Settings', 'Wake time, focus stats, rest day.', '/settings', HsColors.textDim),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (rewards != null)
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/avatar'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              AvatarView(config: {...defaultAvatar, ...rewards.avatar}, rank: rewards.rank, size: 92),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(dash?.displayName ?? 'Hunter', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  if (rewards.equipped != null)
                    Text('«${rewards.equipped!.name}»', style: const TextStyle(color: HsColors.gold)),
                  Text('${rewards.rank}-Rank${dash?.className != null ? ' · ${dash!.className}' : ''}',
                      style: TextStyle(color: rankColor(rewards.rank))),
                  const SizedBox(height: 6),
                  const Text('Tap to edit avatar', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        ),
      const SizedBox(height: 12),
      for (final t in tiles)
        Card(
          color: HsColors.surface,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: t.$5.withValues(alpha: 0.35)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Icon(t.$1, color: t.$5),
            title: Text(t.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(t.$3),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(t.$4),
          ),
        ),
      if (!deen)
        TextButton(
          onPressed: () => context.push('/settings'),
          child: const Text('Turn on the private Deen tracker in Settings', style: TextStyle(color: HsColors.textDim)),
        ),
    ]);
  }
}
