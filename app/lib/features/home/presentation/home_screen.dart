import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../focus/presentation/focus_tab.dart';
import '../../gym/presentation/gym_tab.dart';
import '../../hub/presentation/hub_tab.dart';
import '../../quests/presentation/today_tab.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/notifications_screen.dart';
import '../../social/presentation/social_tab.dart';

/// Which bottom tab is showing (0 Today, 1 Gym, 2 Focus, 3 Social, 4 You). Quest tiles switch tabs with this.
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
          NotificationsBell(onOpen: () async {
            await context.push('/notifications');
            ref.invalidate(notificationsProvider);
          }),
          IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings')),
        ],
      ),
      body: SafeArea(
        child: _TabFader(
          tab: tab,
          child: IndexedStack(index: tab, children: const [TodayTab(), GymTab(), FocusTab(), SocialTab(), HubTab()]),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: ref.read(homeTabProvider.notifier).show,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.fitness_center_outlined), selectedIcon: Icon(Icons.fitness_center), label: 'Gym'),
          NavigationDestination(icon: Icon(Icons.timer_outlined), selectedIcon: Icon(Icons.timer), label: 'Focus'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Social'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'You'),
        ],
      ),
    );
  }
}

/// Softly fades + lifts the tab body in when the bottom tab changes (tabs keep their state).
class _TabFader extends StatefulWidget {
  const _TabFader({required this.tab, required this.child});
  final int tab;
  final Widget child;

  @override
  State<_TabFader> createState() => _TabFaderState();
}

class _TabFaderState extends State<_TabFader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(_TabFader old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.0, end: 1.0).animate(_a),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(_a),
          child: widget.child,
        ),
      );
}
