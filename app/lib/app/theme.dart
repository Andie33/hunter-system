import 'package:material_ui/material_ui.dart';

/// Hunter System palette: dark "System" UI with cyan/violet glow and gold for ranks.
class HsColors {
  static const bg = Color(0xFF0A0C14);
  static const surface = Color(0xFF121626);
  static const surfaceHigh = Color(0xFF1A2035);
  static const cyan = Color(0xFF3BE8FF);
  static const violet = Color(0xFF8B5CF6);
  static const gold = Color(0xFFF5C451);
  static const text = Color(0xFFE6EDF7);
  static const textDim = Color(0xFF8A93A8);
  static const danger = Color(0xFFFF5C7A);
}

/// Colour for each rank letter.
Color rankColor(String rank) => switch (rank) {
      'D' => const Color(0xFF5BD68A),
      'C' => HsColors.cyan,
      'B' => HsColors.violet,
      'A' => HsColors.gold,
      'S' => const Color(0xFFFF6B4A),
      _ => const Color(0xFF9AA3B5),
    };

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: HsColors.cyan,
    onPrimary: HsColors.bg,
    secondary: HsColors.violet,
    onSecondary: Colors.white,
    tertiary: HsColors.gold,
    surface: HsColors.surface,
    onSurface: HsColors.text,
    error: HsColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: HsColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: HsColors.bg,
      foregroundColor: HsColors.text,
      elevation: 0,
      centerTitle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HsColors.surfaceHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: HsColors.cyan),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: HsColors.surfaceHigh,
      selectedColor: HsColors.cyan.withValues(alpha: 0.2),
      side: const BorderSide(color: HsColors.surfaceHigh),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.2),
      ),
    ),
  );
}
