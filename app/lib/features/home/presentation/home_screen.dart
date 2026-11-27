import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_gate.dart';
import '../../../app/theme.dart';
import '../../../core/pwa/pwa.dart';
import '../../../core/widgets/system_panel.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(appGateProvider);
    return ListenableBuilder(
      listenable: gate,
      builder: (context, _) {
        final p = gate.profile;
        return Scaffold(
          appBar: AppBar(
            title: const Text('HUNTER SYSTEM', style: TextStyle(letterSpacing: 4, fontSize: 16)),
            actions: [
              IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings')),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SystemPanel(
                  child: Column(children: [
                    Text('Welcome, ${p?.displayName ?? 'Hunter'}.',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    const Text('The System has registered you. Khush aamdeed!',
                        textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
                  ]),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: HsColors.surface, borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    _RankBadge(rank: p?.overallRank ?? 'E'),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('@${p?.username ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('Level ${p?.hunterLevel ?? 1}  ·  Hunter #${p?.signupNumber ?? '-'}',
                            style: const TextStyle(color: HsColors.textDim)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 20),
                const SystemPanel(
                  title: 'NOTICE',
                  accent: HsColors.violet,
                  child: Text(
                    'Your Awakening has not begun yet.\nIt unlocks in the next System update (M2).',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (!pwaIsStandalone()) ...[
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/install'),
                    icon: const Icon(Icons.install_mobile),
                    label: const Text('Install the app on your home screen'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});
  final String rank;

  @override
  Widget build(BuildContext context) => Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: HsColors.gold, width: 2),
          boxShadow: [BoxShadow(color: HsColors.gold.withValues(alpha: 0.35), blurRadius: 12)],
        ),
        child: Text(rank, style: const TextStyle(color: HsColors.gold, fontSize: 24, fontWeight: FontWeight.w800)),
      );
}
