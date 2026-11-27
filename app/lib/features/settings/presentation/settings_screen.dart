import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../auth/data/auth_repository.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS')),
      body: SafeArea(
        child: ListView(
          children: [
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
