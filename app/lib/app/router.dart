import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/competition/presentation/raid_screen.dart';
import '../features/social/presentation/compare_screen.dart';
import '../features/social/presentation/notifications_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/sign_in_screen.dart';
import '../features/awakening/presentation/awakening_screen.dart';
import '../features/dev/dev_preview.dart';
import '../features/deen/presentation/deen_screen.dart';
import '../features/dungeons/presentation/dungeons_screen.dart';
import '../features/rewards/presentation/rewards_screens.dart';
import '../features/tasks/presentation/tasks_screen.dart';
import '../features/habits/presentation/habits_tab.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/journal/presentation/journal_screen.dart';
import '../features/install_guide/presentation/install_guide_screen.dart';
import '../features/profile/presentation/profile_setup_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'app_gate.dart';
import 'env.dart';
import 'theme.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final gate = ref.watch(appGateProvider);
  return GoRouter(
    initialLocation: '/',
    refreshListenable: gate,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      // The install guide is reachable in every state; dev previews only in dev builds.
      if (loc == '/install' || (Env.dev && loc.startsWith('/dev'))) return null;
      switch (gate.status) {
        case GateStatus.loading:
        case GateStatus.error:
          return loc == '/loading' ? null : '/loading';
        case GateStatus.signedOut:
          return loc == '/sign-in' ? null : '/sign-in';
        case GateStatus.needsProfile:
          return loc == '/setup' ? null : '/setup';
        case GateStatus.needsAwakening:
          return loc == '/awakening' ? null : '/awakening';
        case GateStatus.ready:
          // /setup stays reachable for editing the profile.
          return (loc == '/loading' || loc == '/sign-in' || loc == '/awakening') ? '/' : null;
      }
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/loading', builder: (_, _) => const _LoadingScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const ProfileSetupScreen()),
      GoRoute(path: '/install', builder: (_, _) => const InstallGuideScreen()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/awakening', builder: (_, _) => const AwakeningScreen()),
      GoRoute(path: '/journal', builder: (_, _) => const JournalScreen()),
      GoRoute(path: '/deen', builder: (_, _) => const DeenScreen()),
      GoRoute(path: '/tasks', builder: (_, _) => const TasksScreen()),
      GoRoute(path: '/dungeons', builder: (_, _) => const DungeonsScreen()),
      GoRoute(path: '/rewards', builder: (_, _) => const TitlesChestsScreen()),
      GoRoute(path: '/avatar', builder: (_, _) => const AvatarScreen()),
      GoRoute(path: '/recap', builder: (_, _) => const RecapScreen()),
      GoRoute(path: '/raid', builder: (_, _) => const RaidScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/compare/:id', builder: (_, s) => CompareScreen(userId: s.pathParameters['id']!)),
      GoRoute(
        path: '/habits',
        builder: (_, _) => Scaffold(appBar: AppBar(title: const Text('QUIT STREAKS')), body: const HabitsTab()),
      ),
      if (Env.dev) ...devRoutes,
    ],
  );
});

class _LoadingScreen extends ConsumerWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(appGateProvider);
    return Scaffold(
      body: Center(
        child: ListenableBuilder(
          listenable: gate,
          builder: (context, _) => gate.status == GateStatus.error
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Connection to the System failed.', style: TextStyle(color: HsColors.textDim)),
                  const SizedBox(height: 12),
                  TextButton(onPressed: gate.refresh, child: const Text('RETRY')),
                ])
              : const CircularProgressIndicator(),
        ),
      ),
    );
  }
}
