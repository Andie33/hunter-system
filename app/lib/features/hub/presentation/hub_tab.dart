import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../deen/data/deen_repository.dart';

/// "You" tab: everything personal that is not a daily action.
class HubTab extends ConsumerWidget {
  const HubTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deen = ref.watch(deenEnabledProvider).value ?? false;
    final tiles = <(IconData, String, String, String, Color)>[
      (Icons.edit_note, 'Journal', 'Private writing. Earns Wisdom.', '/journal', HsColors.violet),
      (Icons.shield_outlined, 'Quit streaks', 'Days clean from bad habits.', '/habits', HsColors.violet),
      if (deen) (Icons.mosque_outlined, 'Deen', 'Private. Salah, Quran, adhkar.', '/deen', const Color(0xFF5BD68A)),
      (Icons.settings_outlined, 'Settings', 'Wake time, focus stats, rest day.', '/settings', HsColors.textDim),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final t in tiles)
        Card(
          color: HsColors.surface,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: t.$5.withValues(alpha: 0.35)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
