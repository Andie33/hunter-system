import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../focus/presentation/focus_tab.dart';
import '../../gym/presentation/gym_tab.dart';
import '../../hub/presentation/hub_tab.dart';
import '../../quests/presentation/today_tab.dart';

/// Which bottom tab is showing (0 Today, 1 Gym, 2 Focus, 3 You). Quest tiles switch tabs with this.
class HomeTab extends Notifier<int> {
  @override
  int build() => 0;
  void show(int i) => state = i;
}

final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('HUNTER SYSTEM', style: TextStyle(letterSpacing: 4, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings')),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(index: tab, children: const [TodayTab(), GymTab(), FocusTab(), HubTab()]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        backgroundColor: HsColors.surface,
        indicatorColor: HsColors.cyan.withValues(alpha: 0.18),
        onDestinationSelected: ref.read(homeTabProvider.notifier).show,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.fitness_center_outlined), selectedIcon: Icon(Icons.fitness_center), label: 'Gym'),
          NavigationDestination(icon: Icon(Icons.timer_outlined), selectedIcon: Icon(Icons.timer), label: 'Focus'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'You'),
        ],
      ),
    );
  }
}
