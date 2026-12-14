import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'system_panel.dart';

/// Shows a glowing System window that pops in. Resolves when dismissed.
Future<void> showSystemDialog(
  BuildContext context, {
  String title = 'SYSTEM',
  required Widget body,
  String button = 'OK',
  Color? accent,
}) {
  final accentColor = accent ?? HsColors.cyan;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              type: MaterialType.transparency,
              child: SystemPanel(
                title: title,
                accent: accentColor,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  body,
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accentColor,
                        side: BorderSide(color: accentColor.withValues(alpha: 0.6)),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(button, style: const TextStyle(letterSpacing: 2, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, anim, _, child) {
      final a = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
      );
    },
  );
}

/// Full-screen celebration for level-ups and rank-ups. Tap anywhere to continue.
Future<void> showLevelUp(
  BuildContext context, {
  required String headline,
  required String from,
  required String to,
  String? caption,
  Color? color,
}) {
  final c0 = color ?? HsColors.cyan;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: headline,
    barrierColor: HsColors.bg.withValues(alpha: 0.95),
    transitionDuration: const Duration(milliseconds: 400),
    pageBuilder: (context, _, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Material(
        color: HsColors.bg.withValues(alpha: 0.94),
        child: SizedBox.expand(
          child: Center(child: _LevelUpBody(headline: headline, from: from, to: to, caption: caption, color: c0)),
        ),
      ),
    ),
    transitionBuilder: (context, anim, _, child) => FadeTransition(opacity: anim, child: child),
  );
}

class _LevelUpBody extends StatefulWidget {
  const _LevelUpBody({required this.headline, required this.from, required this.to, this.caption, required this.color});
  final String headline, from, to;
  final String? caption;
  final Color color;

  @override
  State<_LevelUpBody> createState() => _LevelUpBodyState();
}

class _LevelUpBodyState extends State<_LevelUpBody> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final burst = Curves.easeOut.transform((t * 1.6).clamp(0, 1));
        final swap = t > 0.45;
        final pop = Curves.elasticOut.transform(((t - 0.45) / 0.55).clamp(0, 1));
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(alignment: Alignment.center, children: [
            // expanding ring
            Container(
              width: 120 + 160 * burst,
              height: 120 + 160 * burst,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: c.withValues(alpha: (1 - burst) * 0.8), width: 3),
              ),
            ),
            Container(
              width: 150,
              height: 150,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.withValues(alpha: 0.08),
                border: Border.all(color: c, width: 2),
                boxShadow: [BoxShadow(color: c.withValues(alpha: 0.6), blurRadius: 30 + 30 * (swap ? pop : 0))],
              ),
              child: Transform.scale(
                scale: swap ? 0.6 + 0.4 * pop : 1 - 0.3 * (t / 0.45),
                child: Text(swap ? widget.to : widget.from,
                    style: TextStyle(color: c, fontSize: 64, fontWeight: FontWeight.w900, height: 1)),
              ),
            ),
          ]),
          const SizedBox(height: 28),
          Opacity(
            opacity: (t * 2).clamp(0, 1),
            child: Text(widget.headline,
                textAlign: TextAlign.center,
                style: TextStyle(color: c, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
          ),
          if (widget.caption != null) ...[
            const SizedBox(height: 10),
            Opacity(
              opacity: ((t - 0.4) * 2).clamp(0, 1),
              child: Text(widget.caption!,
                  textAlign: TextAlign.center, style: TextStyle(color: HsColors.text, fontSize: 15)),
            ),
          ],
          const SizedBox(height: 40),
          Opacity(
            opacity: ((t - 0.8) * 5).clamp(0, 1),
            child: Text('tap to continue', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          ),
        ]);
      },
    );
  }
}
