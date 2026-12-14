import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Glowing progress bar that animates whenever [value] changes.
class XpBar extends StatelessWidget {
  const XpBar({super.key, required this.value, Color? color, this.height = 8}) : _color = color;
  final double value;
  final Color? _color;
  Color get color => _color ?? HsColors.cyan;
  final double height;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Container(
        height: height,
        decoration: BoxDecoration(color: HsColors.surfaceHigh, borderRadius: BorderRadius.circular(height)),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              gradient: LinearGradient(colors: [color.withValues(alpha: 0.7), color]),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)],
            ),
          ),
        ),
      ),
    );
  }
}

/// A number that ticks up to its new value.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, this.style, this.prefix = '', this.suffix = '', this.from});
  final int value;
  final int? from;
  final TextStyle? style;
  final String prefix, suffix;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: (from ?? value).toDouble(), end: value.toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text('$prefix${v.round()}$suffix', style: style),
      );
}
