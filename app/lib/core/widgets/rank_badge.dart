import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

class RankBadge extends StatelessWidget {
  const RankBadge({super.key, required this.rank, this.size = 56});
  final String rank;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = rankColor(rank);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.withValues(alpha: 0.08),
        border: Border.all(color: c, width: size > 40 ? 2 : 1.4),
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: size / 4)],
      ),
      child: Text(rank,
          style: TextStyle(color: c, fontSize: size * 0.43, fontWeight: FontWeight.w800, height: 1)),
    );
  }
}
