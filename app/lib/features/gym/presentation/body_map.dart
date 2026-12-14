import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../domain/gym.dart';

/// Anatomical body figure: muscles glow in their rank colour. Tap a muscle for details,
/// tap FRONT/BACK (or swipe sideways) to turn the figure around.
class BodyMap extends ConsumerStatefulWidget {
  const BodyMap({super.key, required this.muscles});
  final List<MuscleRank> muscles;

  @override
  ConsumerState<BodyMap> createState() => _BodyMapState();
}

class _BodyMapState extends ConsumerState<BodyMap> with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _back = false; // target side
  String? _selected;

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _turn(bool back) {
    if (back == _back) return;
    ref.read(feedbackProvider.notifier).play(Fx.tap);
    setState(() {
      _back = back;
      _selected = null;
    });
    back ? _flip.forward() : _flip.reverse();
  }

  void _tap(Offset local, Size size) {
    final showingBack = _flip.value >= 0.5;
    final p = _BodyPainter.toFigure(local, size);
    String? hit;
    for (final (code, path) in showingBack ? _Shapes.back : _Shapes.front) {
      if (path.contains(p)) hit = code;
    }
    if (hit == null && _selected == null) return;
    ref.read(feedbackProvider.notifier).play(Fx.tap);
    setState(() => _selected = hit == _selected ? null : hit);
  }

  @override
  Widget build(BuildContext context) {
    final ranks = {for (final m in widget.muscles) m.code: m};
    final sel = _selected == null ? null : ranks[_selected];
    return Column(children: [
      _SideToggle(back: _back, onChanged: _turn),
      const SizedBox(height: 6),
      SizedBox(
        height: 340,
        child: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition, size),
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 200) _turn(!_back);
            },
            child: AnimatedBuilder(
              animation: _flip,
              builder: (context, _) {
                final t = Curves.easeInOutCubic.transform(_flip.value);
                final angle = t * math.pi;
                final showBack = t >= 0.5;
                // Turn around the vertical axis; past halfway the back is drawn (un-mirrored).
                final m = Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(showBack ? angle - math.pi : angle);
                return Transform(
                  alignment: Alignment.center,
                  transform: m,
                  child: CustomPaint(
                    size: size,
                    painter: _BodyPainter(ranks: ranks, back: showBack, selected: _selected),
                  ),
                );
              },
            ),
          );
        }),
      ),
      const SizedBox(height: 8),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: sel == null
              ? Padding(
                  key: const ValueKey('hint'),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('Tap a muscle for details', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
                )
              : _MuscleDetail(key: ValueKey(sel.code), m: sel),
        ),
      ),
      const SizedBox(height: 10),
      const _Legend(),
    ]);
  }
}

class _SideToggle extends StatelessWidget {
  const _SideToggle({required this.back, required this.onChanged});
  final bool back;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool isBack) {
      final on = back == isBack;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: '$label view',
          child: GestureDetector(
            onTap: () => onChanged(isBack),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? HsColors.cyan.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(label,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                    color: on ? HsColors.cyan : HsColors.textDim,
                  )),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 200,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: HsColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [seg('FRONT', false), seg('BACK', true)]),
    );
  }
}

class _MuscleDetail extends StatelessWidget {
  const _MuscleDetail({super.key, required this.m});
  final MuscleRank m;

  @override
  Widget build(BuildContext context) {
    final c = rankColor(m.rank);
    final last = m.lastTrained == null ? 'Not trained yet' : 'Last trained ${m.lastTrained}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.withValues(alpha: 0.18),
            border: Border.all(color: c, width: 1.5),
          ),
          child: Text(m.rank, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 18)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.5, color: HsColors.text)),
            const SizedBox(height: 2),
            Text('$last  ·  ${m.sets28d} sets in 28 days', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final r in const ['E', 'D', 'C', 'B', 'A', 'S'])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: rankColor(r), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 4),
                Text(r, style: TextStyle(color: HsColors.textDim, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
        ],
      );
}

const _order = {'E': 0, 'D': 1, 'C': 2, 'B': 3, 'A': 4, 'S': 5};

/// Figure geometry in a 200 x 400 box. Left half is drawn by hand and mirrored for the right.
class _Shapes {
  static const w = 200.0, h = 400.0;

  static Offset _m(Offset p) => Offset(w - p.dx, p.dy);

  /// Builds a closed path from a start point and cubic segments [c1, c2, end], plus its mirror.
  static Path _pair(Offset start, List<List<Offset>> segs) {
    Path one(Offset Function(Offset) f) {
      final p = Path()..moveTo(f(start).dx, f(start).dy);
      for (final s in segs) {
        if (s.length == 1) {
          p.lineTo(f(s[0]).dx, f(s[0]).dy);
        } else {
          p.cubicTo(f(s[0]).dx, f(s[0]).dy, f(s[1]).dx, f(s[1]).dy, f(s[2]).dx, f(s[2]).dy);
        }
      }
      return p..close();
    }

    return Path()
      ..addPath(one((o) => o), Offset.zero)
      ..addPath(one(_m), Offset.zero);
  }

  static Path _rr(double l, double t, double r, double b, double rad) {
    final p = Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));
    return p..addRRect(RRect.fromLTRBR(w - r, t, w - l, b, Radius.circular(rad)));
  }

  /// Body outline, left side top-to-crotch as cubic segments from (92, 58).
  static final List<List<Offset>> _outlineLeft = [
    [const Offset(92, 64), const Offset(91, 68), const Offset(90, 72)], // neck
    [const Offset(80, 77), const Offset(70, 78), const Offset(62, 83)], // trapezius slope
    [const Offset(51, 88), const Offset(45, 98), const Offset(45, 112)], // deltoid
    [const Offset(43, 130), const Offset(40, 145), const Offset(40, 162)], // upper arm
    [const Offset(37, 182), const Offset(32, 200), const Offset(30, 216)], // forearm
    [const Offset(24, 232), const Offset(28, 246), const Offset(36, 244)], // hand
    [const Offset(42, 242), const Offset(40, 228), const Offset(42, 218)],
    [const Offset(46, 200), const Offset(52, 186), const Offset(53, 168)], // inner forearm
    [const Offset(55, 150), const Offset(57, 132), const Offset(62, 116)], // inner upper arm
    [const Offset(63, 140), const Offset(68, 165), const Offset(67, 186)], // torso side / waist
    [const Offset(66, 200), const Offset(60, 212), const Offset(60, 228)], // hip
    [const Offset(59, 260), const Offset(63, 285), const Offset(68, 302)], // outer thigh
    [const Offset(70, 310), const Offset(70, 316), const Offset(69, 322)], // knee
    [const Offset(64, 342), const Offset(68, 362), const Offset(72, 378)], // calf
    [const Offset(72, 386), const Offset(66, 392), const Offset(70, 396)], // foot
    [const Offset(80, 398), const Offset(92, 398), const Offset(93, 392)],
    [const Offset(92, 378), const Offset(91, 366), const Offset(91, 350)], // inner calf
    [const Offset(92, 332), const Offset(89, 318), const Offset(91, 304)], // inner knee
    [const Offset(94, 280), const Offset(95, 258), const Offset(100, 236)], // inner thigh to crotch
  ];

  static final Path outline = () {
    const start = Offset(92, 58);
    final p = Path()..moveTo(start.dx, start.dy);
    for (final s in _outlineLeft) {
      p.cubicTo(s[0].dx, s[0].dy, s[1].dx, s[1].dy, s[2].dx, s[2].dy);
    }
    // Mirror back up the right side (reverse each segment).
    var prevEnd = start;
    final ends = <Offset>[start, for (final s in _outlineLeft) s[2]];
    for (var i = _outlineLeft.length - 1; i >= 0; i--) {
      final s = _outlineLeft[i];
      prevEnd = ends[i];
      final a = _m(s[1]), b = _m(s[0]), e = _m(prevEnd);
      p.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
    }
    return p..close();
  }();

  static final Path _delts = _pair(const Offset(70, 86), [
    [const Offset(56, 86), const Offset(47, 96), const Offset(48, 112)],
    [const Offset(49, 122), const Offset(52, 128), const Offset(55, 130)],
    [const Offset(58, 116), const Offset(64, 100), const Offset(74, 92)],
  ]);

  static final Path _forearms = _pair(const Offset(48, 174), [
    [const Offset(41, 190), const Offset(36, 204), const Offset(34, 214)],
    [const Offset(40, 216)],
    [const Offset(44, 204), const Offset(50, 190), const Offset(52, 178)],
  ]);

  static final Path _calvesFront = _pair(const Offset(74, 324), [
    [const Offset(70, 340), const Offset(72, 358), const Offset(77, 372)],
    [const Offset(84, 372)],
    [const Offset(88, 354), const Offset(88, 336), const Offset(86, 322)],
  ]);

  static final List<(String, Path)> front = [
    (
      'chest',
      _pair(const Offset(98, 92), [
        [const Offset(74, 89)],
        [const Offset(66, 94), const Offset(62, 106), const Offset(66, 118)],
        [const Offset(76, 128), const Offset(90, 130), const Offset(98, 126)],
      ])
    ),
    ('shoulders', _delts),
    (
      'arms',
      _pair(const Offset(53, 128), [
        [const Offset(47, 140), const Offset(46, 156), const Offset(49, 166)],
        [const Offset(54, 162), const Offset(58, 146), const Offset(59, 128)],
      ])..addPath(_forearms, Offset.zero)
    ),
    (
      'core',
      (_rr(87, 134, 98, 150, 3)
            ..addPath(_rr(87, 153, 98, 169, 3), Offset.zero)
            ..addPath(_rr(87, 172, 98, 192, 3), Offset.zero))
        ..addPath(
            _pair(const Offset(71, 132), [
              [const Offset(67, 150), const Offset(69, 174), const Offset(73, 192)],
              [const Offset(84, 198)],
              [const Offset(84, 136)],
            ]),
            Offset.zero)
    ),
    (
      'quads',
      _pair(const Offset(70, 228), [
        [const Offset(64, 252), const Offset(66, 284), const Offset(74, 300)],
        [const Offset(80, 306), const Offset(89, 305), const Offset(93, 296)],
        [const Offset(96, 272), const Offset(95, 248), const Offset(96, 236)],
        [const Offset(88, 230), const Offset(78, 228), const Offset(70, 228)],
      ])
    ),
    ('calves', _calvesFront),
  ];

  static final List<(String, Path)> back = [
    (
      'back',
      _pair(const Offset(100, 64), [
        [const Offset(94, 70), const Offset(80, 80), const Offset(70, 85)],
        [const Offset(80, 92), const Offset(92, 104), const Offset(100, 120)],
      ])
        ..addPath(
            _pair(const Offset(68, 110), [
              [const Offset(63, 132), const Offset(70, 160), const Offset(84, 180)],
              [const Offset(92, 172), const Offset(97, 150), const Offset(97, 128)],
              [const Offset(90, 118), const Offset(80, 111), const Offset(68, 110)],
            ]),
            Offset.zero)
    ),
    ('shoulders', _delts),
    (
      'arms',
      _pair(const Offset(52, 128), [
        [const Offset(46, 140), const Offset(45, 156), const Offset(49, 168)],
        [const Offset(55, 162), const Offset(58, 146), const Offset(58, 128)],
      ])..addPath(_forearms, Offset.zero)
    ),
    (
      'core',
      _pair(const Offset(90, 140), [
        [const Offset(88, 160), const Offset(88, 180), const Offset(90, 198)],
        [const Offset(98, 198)],
        [const Offset(98, 140)],
      ])
    ),
    (
      'hamstrings',
      _pair(const Offset(98, 202), [
        [const Offset(86, 198), const Offset(70, 202), const Offset(65, 218)],
        [const Offset(64, 234), const Offset(80, 244), const Offset(98, 240)],
      ])
        ..addPath(
            _pair(const Offset(70, 250), [
              [const Offset(66, 272), const Offset(70, 290), const Offset(76, 304)],
              [const Offset(92, 304)],
              [const Offset(96, 282), const Offset(96, 264), const Offset(94, 248)],
            ]),
            Offset.zero)
    ),
    (
      'calves',
      _pair(const Offset(72, 320), [
        [const Offset(64, 338), const Offset(67, 358), const Offset(78, 372)],
        [const Offset(84, 364), const Offset(89, 346), const Offset(88, 322)],
        [const Offset(84, 314), const Offset(76, 314), const Offset(72, 320)],
      ])
    ),
  ];
}

class _BodyPainter extends CustomPainter {
  _BodyPainter({required this.ranks, required this.back, required this.selected});
  final Map<String, MuscleRank> ranks;
  final bool back;
  final String? selected;
  final HsPalette pal = HsColors.current;

  static double _scale(Size s) => math.min(s.height / _Shapes.h, s.width / _Shapes.w);
  static Offset _origin(Size s) {
    final k = _scale(s);
    return Offset((s.width - _Shapes.w * k) / 2, (s.height - _Shapes.h * k) / 2);
  }

  /// Converts a point on the widget into figure coordinates (for tap hit tests).
  static Offset toFigure(Offset local, Size size) => (local - _origin(size)) / _scale(size);

  @override
  void paint(Canvas canvas, Size size) {
    final k = _scale(size);
    final o = _origin(size);

    // Floor glow under the feet.
    final floor = Rect.fromCenter(center: Offset(size.width / 2, o.dy + 396 * k), width: 150 * k, height: 18 * k);
    canvas.drawOval(
      floor,
      Paint()
        ..shader = RadialGradient(colors: [pal.cyan.withValues(alpha: 0.28), pal.cyan.withValues(alpha: 0)])
            .createShader(floor),
    );

    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(k);

    // Silhouette.
    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [pal.surfaceHigh, Color.lerp(pal.surfaceHigh, pal.bg, 0.5)!],
      ).createShader(const Rect.fromLTWH(0, 0, _Shapes.w, _Shapes.h));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = pal.cyan.withValues(alpha: 0.35);
    final head = Rect.fromCenter(center: const Offset(100, 34), width: 38, height: 48);
    canvas.drawOval(head, body);
    canvas.drawOval(head, edge);
    canvas.drawPath(_Shapes.outline, body);
    canvas.drawPath(_Shapes.outline, edge);

    // Muscles.
    for (final (code, path) in back ? _Shapes.back : _Shapes.front) {
      final m = ranks[code];
      final r = m?.rank ?? 'E';
      final lvl = _order[r] ?? 0;
      final trained = (m?.sets28d ?? 0) > 0 || lvl > 0;
      final c = rankColor(r);
      final isSel = code == selected;
      if (lvl >= 3 || isSel) {
        canvas.drawPath(
          path,
          Paint()
            ..color = c.withValues(alpha: isSel ? 0.55 : 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, isSel ? 7 : 5),
        );
      }
      canvas.drawPath(path, Paint()..color = c.withValues(alpha: trained ? 0.32 + 0.1 * lvl : 0.14));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 2 : 1
          ..color = isSel ? pal.text : c.withValues(alpha: trained ? 0.85 : 0.35),
      );
    }

    // Spine line on the back, centre line on the front.
    canvas.drawLine(
      Offset(100, back ? 70 : 128),
      Offset(100, back ? 198 : 194),
      Paint()
        ..strokeWidth = 1
        ..color = pal.textDim.withValues(alpha: 0.25),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.ranks != ranks || old.back != back || old.selected != selected || old.pal != pal;
}
