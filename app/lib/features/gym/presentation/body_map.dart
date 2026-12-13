import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// Simple front/back body heatmap. Each muscle region is tinted by its rank.
class BodyMap extends StatelessWidget {
  const BodyMap({super.key, required this.ranks});
  final Map<String, String> ranks;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      SizedBox(
        height: 220,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Expanded(child: CustomPaint(painter: _BodyPainter(ranks: ranks, back: false), child: const SizedBox.expand())),
          Expanded(child: CustomPaint(painter: _BodyPainter(ranks: ranks, back: true), child: const SizedBox.expand())),
        ]),
      ),
      const Row(children: [
        Expanded(child: Text('FRONT', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 10, letterSpacing: 2))),
        Expanded(child: Text('BACK', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 10, letterSpacing: 2))),
      ]),
    ]);
  }
}

const _order = {'E': 0, 'D': 1, 'C': 2, 'B': 3, 'A': 4, 'S': 5};

class _BodyPainter extends CustomPainter {
  _BodyPainter({required this.ranks, required this.back});
  final Map<String, String> ranks;
  final bool back;

  @override
  void paint(Canvas canvas, Size size) {
    // Figure drawn in a 100 x 200 box, centred and scaled to fit.
    final s = (size.height / 200).clamp(0.0, size.width / 100);
    canvas.translate((size.width - 100 * s) / 2, (size.height - 200 * s) / 2);
    canvas.scale(s);

    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = HsColors.textDim.withValues(alpha: 0.5);
    Paint fill(String muscle) {
      final r = ranks[muscle] ?? 'E';
      final a = 0.18 + 0.15 * (_order[r] ?? 0);
      return Paint()..color = rankColor(r).withValues(alpha: a);
    }

    void part(String muscle, RRect r) {
      canvas.drawRRect(r, fill(muscle));
      canvas.drawRRect(r, outline);
    }

    RRect box(double l, double t, double r, double b, [double rad = 6]) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(rad));

    // head + neck
    canvas.drawCircle(const Offset(50, 18), 12, Paint()..color = HsColors.surfaceHigh);
    canvas.drawCircle(const Offset(50, 18), 12, outline);
    canvas.drawRect(const Rect.fromLTRB(45, 29, 55, 36), Paint()..color = HsColors.surfaceHigh);

    // shoulders
    part('shoulders', box(20, 37, 36, 52, 8));
    part('shoulders', box(64, 37, 80, 52, 8));
    // arms (upper + forearm)
    for (final x in [16.0, 72.0]) {
      part('arms', box(x, 54, x + 12, 82));
      part('arms', box(x - 1, 84, x + 10, 110, 5));
    }

    if (!back) {
      part('chest', box(36, 38, 49.5, 60));
      part('chest', box(50.5, 38, 64, 60));
      part('core', box(38, 62, 62, 100));
      part('quads', box(36, 104, 49, 150, 7));
      part('quads', box(51, 104, 64, 150, 7));
      part('calves', box(37, 156, 48, 192, 5));
      part('calves', box(52, 156, 63, 192, 5));
    } else {
      part('back', box(36, 38, 64, 98));
      part('hamstrings', box(36, 100, 64, 118, 8));
      part('hamstrings', box(36, 120, 49, 152, 7));
      part('hamstrings', box(51, 120, 64, 152, 7));
      part('calves', box(37, 156, 48, 192, 8));
      part('calves', box(52, 156, 63, 192, 8));
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.ranks != ranks || old.back != back;
}
