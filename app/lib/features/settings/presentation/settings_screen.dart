import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../game/data/game_repository.dart';
import '../../auth/data/auth_repository.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fb = ref.watch(feedbackProvider);
    void save({bool? sound, bool? haptics}) {
      ref.read(feedbackProvider.notifier).set(sound: sound, haptics: haptics);
      final now = ref.read(feedbackProvider);
      if (now.sound) ref.read(feedbackProvider.notifier).play(Fx.tap);
      // Mirror to the database; failures are harmless (the local setting already applies).
      ref.read(gameRepositoryProvider).saveFeedbackSettings(sound: now.sound, haptics: now.haptics).ignore();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS')),
      body: SafeArea(
        child: ListView(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.volume_up_outlined),
              title: const Text('Sound effects'),
              value: fb.sound,
              onChanged: (v) => save(sound: v),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.vibration),
              title: const Text('Vibration'),
              subtitle: const Text('Android only. iPhone browsers do not support it.'),
              value: fb.haptics,
              onChanged: (v) => save(haptics: v),
            ),
            const Divider(color: HsColors.surfaceHigh),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Edit profile'),
              onTap: () => context.push('/setup'),
            ),
            ListTile(
              leading: const Icon(Icons.install_mobile),
              title: const Text('Install on home screen'),
              onTap: () => context.push('/install'),
            ),
            const Divider(color: HsColors.surfaceHigh),
            ListTile(
              leading: const Icon(Icons.logout, color: HsColors.danger),
              title: const Text('Sign out', style: TextStyle(color: HsColors.danger)),
              onTap: () => ref.read(authRepositoryProvider).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
