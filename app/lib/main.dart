import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/env.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'core/feedback/feedback_platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dev builds expose the accessibility tree so automated UI checks can find buttons.
  if (Env.dev) SemanticsBinding.instance.ensureSemantics();
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseKey);
  runApp(const ProviderScope(child: HunterApp()));
}

class HunterApp extends ConsumerWidget {
  const HunterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(themeProvider);
    // Widgets read HsColors directly, so a theme change must rebuild the whole tree (state is kept).
    ref.listen(themeProvider, (_, p) {
      platformSetChrome(p.bg, p.cyan);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void rebuild(Element e) {
          e.markNeedsBuild();
          e.visitChildren(rebuild);
        }
        (context as Element).visitChildren(rebuild);
      });
    });
    return MaterialApp.router(
      title: 'Hunter System',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(palette),
      themeAnimationDuration: const Duration(milliseconds: 350),
      scrollBehavior: const _SmoothScroll(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}

/// iOS-style bounce everywhere, and mouse/trackpad drag on desktop browsers.
class _SmoothScroll extends MaterialScrollBehavior {
  const _SmoothScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
