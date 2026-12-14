import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// The glowing "System" window used for System messages and key cards.
class SystemPanel extends StatelessWidget {
  const SystemPanel({super.key, this.title = 'SYSTEM', required this.child, Color? accent}) : _accent = accent;

  final String title;
  final Widget child;
  final Color? _accent;
  Color get accent => _accent ?? HsColors.cyan;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: HsColors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.8), width: 1.2),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.25), blurRadius: 18, spreadRadius: 1)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: accent.withValues(alpha: 0.35))),
            ),
            child: Text(
              '[ $title ]',
              textAlign: TextAlign.center,
              style: TextStyle(color: accent, fontWeight: FontWeight.w700, letterSpacing: 3, fontSize: 12),
            ),
          ),
          Padding(padding: const EdgeInsets.all(18), child: child),
        ],
      ),
    );
  }
}
