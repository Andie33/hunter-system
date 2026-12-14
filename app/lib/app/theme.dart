import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/feedback/feedback_platform.dart';

/// One colour theme. `cyan` is the main accent and `violet` the secondary one (names kept from the
/// original dark theme so the whole app reads the same fields).
class HsPalette {
  const HsPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.cyan,
    required this.violet,
    required this.gold,
    required this.text,
    required this.textDim,
    required this.danger,
  });
  final String id, name;
  final Brightness brightness;
  final Color bg, surface, surfaceHigh, cyan, violet, gold, text, textDim, danger;

  bool get isLight => brightness == Brightness.light;
}

const hsPalettes = <HsPalette>[
  HsPalette(
    id: 'system', name: 'System', brightness: Brightness.dark,
    bg: Color(0xFF0A0C14), surface: Color(0xFF121626), surfaceHigh: Color(0xFF1A2035),
    cyan: Color(0xFF3BE8FF), violet: Color(0xFF8B5CF6), gold: Color(0xFFF5C451),
    text: Color(0xFFE6EDF7), textDim: Color(0xFF8A93A8), danger: Color(0xFFFF5C7A),
  ),
  HsPalette(
    id: 'daylight', name: 'Daylight', brightness: Brightness.light,
    bg: Color(0xFFF3F5FA), surface: Color(0xFFFFFFFF), surfaceHigh: Color(0xFFE6EAF2),
    cyan: Color(0xFF0E7C9E), violet: Color(0xFF6D3FD1), gold: Color(0xFFB27A12),
    text: Color(0xFF151A26), textDim: Color(0xFF5E687A), danger: Color(0xFFD6264D),
  ),
  HsPalette(
    id: 'crimson', name: 'Crimson', brightness: Brightness.dark,
    bg: Color(0xFF120809), surface: Color(0xFF1E0F12), surfaceHigh: Color(0xFF2B161A),
    cyan: Color(0xFFFF4D5E), violet: Color(0xFFFF9A62), gold: Color(0xFFF5C451),
    text: Color(0xFFF6E9EB), textDim: Color(0xFFA98F95), danger: Color(0xFFFFB13D),
  ),
  HsPalette(
    id: 'emerald', name: 'Emerald', brightness: Brightness.dark,
    bg: Color(0xFF06110C), surface: Color(0xFF0D1C15), surfaceHigh: Color(0xFF14291F),
    cyan: Color(0xFF34E89E), violet: Color(0xFF5CC8FF), gold: Color(0xFFF5C451),
    text: Color(0xFFE5F5EC), textDim: Color(0xFF84A395), danger: Color(0xFFFF5C7A),
  ),
  HsPalette(
    id: 'amethyst', name: 'Amethyst', brightness: Brightness.dark,
    bg: Color(0xFF0D0A16), surface: Color(0xFF171227), surfaceHigh: Color(0xFF221A38),
    cyan: Color(0xFFB58CFF), violet: Color(0xFF5EEAD4), gold: Color(0xFFF5C451),
    text: Color(0xFFEEE8FA), textDim: Color(0xFF9A8FB3), danger: Color(0xFFFF5C7A),
  ),
];

/// Current theme colours. Read at build time; a theme change rebuilds every widget (see main.dart).
class HsColors {
  static HsPalette current = hsPalettes.first;

  static Color get bg => current.bg;
  static Color get surface => current.surface;
  static Color get surfaceHigh => current.surfaceHigh;
  static Color get cyan => current.cyan;
  static Color get violet => current.violet;
  static Color get gold => current.gold;
  static Color get text => current.text;
  static Color get textDim => current.textDim;
  static Color get danger => current.danger;

  /// Positive / "up" green, darker on light themes so it stays readable.
  static Color get good => current.isLight ? const Color(0xFF1E8E4E) : const Color(0xFF4ADE80);
}

/// Saved per device (localStorage), applied before the first frame.
class ThemeController extends Notifier<HsPalette> {
  static const _key = 'hs.theme';

  @override
  HsPalette build() {
    final id = platformPrefGet(_key);
    final p = hsPalettes.firstWhere((p) => p.id == id, orElse: () => hsPalettes.first);
    HsColors.current = p;
    return p;
  }

  void select(HsPalette p) {
    HsColors.current = p;
    platformPrefSet(_key, p.id);
    state = p;
  }
}

final themeProvider = NotifierProvider<ThemeController, HsPalette>(ThemeController.new);

/// Colour for each rank letter (fixed hues so ranks mean the same in every theme; darker on light).
Color rankColor(String rank) {
  final light = HsColors.current.isLight;
  return switch (rank) {
    'D' => light ? const Color(0xFF1E9E55) : const Color(0xFF5BD68A),
    'C' => light ? const Color(0xFF0E86B0) : const Color(0xFF3BC8FF),
    'B' => light ? const Color(0xFF7A3FE0) : const Color(0xFF9B6BFF),
    'A' => light ? const Color(0xFFC08A12) : const Color(0xFFF5C451),
    'S' => light ? const Color(0xFFE0452A) : const Color(0xFFFF6B4A),
    _ => light ? const Color(0xFF7A8396) : const Color(0xFF9AA3B5),
  };
}

/// Smooth fade + slight rise between pages (cheap on budget phones).
class _FadeRiseTransitions extends PageTransitionsBuilder {
  const _FadeRiseTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.035), end: Offset.zero).animate(curved),
        child: FadeTransition(
          // the page underneath dims slightly as a new one arrives
          opacity: Tween(begin: 1.0, end: 0.85).animate(secondaryAnimation),
          child: child,
        ),
      ),
    );
  }
}

ThemeData buildTheme(HsPalette p) {
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.cyan,
    onPrimary: p.isLight ? Colors.white : p.bg,
    secondary: p.violet,
    onSecondary: p.isLight ? Colors.white : p.bg,
    tertiary: p.gold,
    onTertiary: p.bg,
    surface: p.surface,
    onSurface: p.text,
    surfaceContainerHighest: p.surfaceHigh,
    surfaceContainerHigh: p.surfaceHigh,
    surfaceContainer: p.surface,
    surfaceContainerLow: p.surface,
    onSurfaceVariant: p.textDim,
    outline: p.textDim.withValues(alpha: 0.5),
    outlineVariant: p.surfaceHigh,
    error: p.danger,
    onError: Colors.white,
  );
  const transitions = _FadeRiseTransitions();
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: p.brightness);
  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: transitions,
      TargetPlatform.iOS: transitions,
      TargetPlatform.linux: transitions,
      TargetPlatform.macOS: transitions,
      TargetPlatform.windows: transitions,
      TargetPlatform.fuchsia: transitions,
    }),
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    iconTheme: IconThemeData(color: p.text),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: p.isLight ? 1 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.textDim.withValues(alpha: 0.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.isLight ? p.text : p.surfaceHigh,
      contentTextStyle: TextStyle(color: p.isLight ? p.bg : p.text),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.cyan.withValues(alpha: 0.18),
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? p.cyan : p.textDim,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.cyan : p.textDim)),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: p.cyan,
      labelColor: p.cyan,
      unselectedLabelColor: p.textDim,
      dividerColor: p.surfaceHigh,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    dividerTheme: DividerThemeData(color: p.surfaceHigh),
    listTileTheme: ListTileThemeData(iconColor: p.textDim),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.bg : p.textDim),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.cyan : p.surfaceHigh),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.cyan, linearTrackColor: p.surfaceHigh),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.cyan),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surfaceHigh,
      selectedColor: p.cyan.withValues(alpha: 0.2),
      side: BorderSide(color: p.surfaceHigh),
      labelStyle: TextStyle(color: p.text),
      checkmarkColor: p.cyan,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.2),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.cyan,
        side: BorderSide(color: p.cyan.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
