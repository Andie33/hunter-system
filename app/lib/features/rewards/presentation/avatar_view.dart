import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// Colours for cosmetics that carry one (mirrors the seed; unknown codes fall back).
const cosmeticColors = <String, Color>{
  'skin_1': Color(0xFFF1C9A5), 'skin_2': Color(0xFFDDA97C), 'skin_3': Color(0xFFC08A5B), 'skin_4': Color(0xFF9A6A43),
  'skin_5': Color(0xFF6E4A2F),
  'hc_black': Color(0xFF1B1B1F), 'hc_brown': Color(0xFF4A2F1E), 'hc_auburn': Color(0xFF7A3A1E), 'hc_grey': Color(0xFF8C8C93),
  'hc_silver': Color(0xFFD9E2EC), 'hc_crimson': Color(0xFFB3123A), 'hc_azure': Color(0xFF2F8CFF),
  'oc_white': Color(0xFFE8ECF2), 'oc_black': Color(0xFF22252E), 'oc_navy': Color(0xFF1F3157), 'oc_olive': Color(0xFF4E5A2E),
  'oc_maroon': Color(0xFF6B1F2A), 'oc_teal': Color(0xFF1D6E6A), 'oc_gold': Color(0xFFC8A040), 'oc_violet': Color(0xFF6D3FD1),
  'aura_ember': Color(0xFFFF7A3D), 'aura_frost': Color(0xFF7FD8FF), 'aura_void': Color(0xFF9B5CFF),
  'bg_night': Color(0xFF0E1324), 'bg_city': Color(0xFF1B2142), 'bg_hills': Color(0xFF2A2140), 'bg_gate': Color(0xFF10304A),
  'bg_void': Color(0xFF160A2A),
  'frame_bronze': Color(0xFFB07A45), 'frame_silver': Color(0xFFC9D3DD), 'frame_founder': Color(0xFFF5C451),
};

/// Layered 2D avatar drawn from a config map (slot -> cosmetic code). Cheap to paint.
class AvatarView extends StatelessWidget {
  const AvatarView({super.key, required this.config, required this.rank, this.size = 120, this.dusty = false});
  final Map<String, String> config;
  final String rank;
  final double size;

  /// Greyed out (inactive players, used by social screens).
  final bool dusty;

  @override
  Widget build(BuildContext context) {
    final child = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AvatarPainter(config, rank)),
    );
    if (!dusty) return child;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0, 0, 0, 0.6, 0, //
      ]),
      child: child,
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.c, this.rank);
  final HsPalette pal = HsColors.current;
  final Map<String, String> c;
  final String rank;

  String _get(String slot, String def) => c[slot]?.isNotEmpty == true ? c[slot]! : def;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.scale(s);
    const center = Offset(50, 50);
    final clip = Path()..addOval(Rect.fromCircle(center: center, radius: 48));

    // background
    canvas.drawCircle(center, 48, Paint()..color = cosmeticColors[_get('background', 'bg_night')] ?? HsColors.surface);
    canvas.save();
    canvas.clipPath(clip);
    _scenery(canvas);

    // aura: rank colour, or a cosmetic aura
    final auraCode = _get('aura', 'aura_none');
    final auraColor = cosmeticColors[auraCode] ?? rankColor(rank);
    const order = {'E': 0, 'D': 1, 'C': 2, 'B': 3, 'A': 4, 'S': 5};
    final strength = auraCode != 'aura_none' ? 0.55 : 0.12 + 0.09 * (order[rank] ?? 0);
    canvas.drawCircle(
      const Offset(50, 58),
      34,
      Paint()
        ..shader = RadialGradient(colors: [auraColor.withValues(alpha: strength), auraColor.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: const Offset(50, 58), radius: 40)),
    );

    final skin = cosmeticColors[_get('skin', 'skin_3')]!;
    final hairC = cosmeticColors[_get('hair_color', 'hc_black')]!;
    final cloth = cosmeticColors[_get('outfit_color', 'oc_navy')]!;
    final outfit = _get('outfit', 'out_tshirt');
    final head = _get('headwear', 'hw_none');
    final hair = _get('hair', 'hair_short');

    // hood / long hair sit behind the head
    if (outfit == 'out_hoodie' || head == 'hw_hood') {
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 40), width: 40, height: 44), Paint()..color = _shade(head == 'hw_hood' ? const Color(0xFF1E2233) : cloth, -0.15));
    }
    if (head != 'hw_hijab' && (hair == 'hair_long' || hair == 'hair_bun')) {
      if (hair == 'hair_long') {
        canvas.drawRRect(RRect.fromLTRBR(32, 30, 68, 66, const Radius.circular(14)), Paint()..color = hairC);
      } else {
        canvas.drawCircle(const Offset(50, 19), 7, Paint()..color = hairC);
      }
    }

    _body(canvas, outfit, cloth, skin);

    // neck + head
    canvas.drawRect(const Rect.fromLTRB(45, 50, 55, 62), Paint()..color = _shade(skin, -0.08));
    if (head == 'hw_hijab') {
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 42), width: 40, height: 46), Paint()..color = cloth);
      canvas.drawPath(
          Path()
            ..moveTo(30, 48)
            ..quadraticBezierTo(50, 72, 70, 48)
            ..lineTo(72, 66)
            ..quadraticBezierTo(50, 74, 28, 66)
            ..close(),
          Paint()..color = cloth);
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 40), width: 28, height: 32), Paint()..color = skin);
    // ears
    if (head != 'hw_hijab') {
      canvas.drawOval(Rect.fromCenter(center: const Offset(36, 41), width: 4, height: 7), Paint()..color = skin);
      canvas.drawOval(Rect.fromCenter(center: const Offset(64, 41), width: 4, height: 7), Paint()..color = skin);
    }

    // face
    final dark = Paint()..color = const Color(0xFF15161C);
    canvas.drawCircle(const Offset(44.5, 40), 1.6, dark);
    canvas.drawCircle(const Offset(55.5, 40), 1.6, dark);
    canvas.drawPath(
      Path()
        ..moveTo(46, 48)
        ..quadraticBezierTo(50, 50.5, 54, 48),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = _shade(skin, -0.4),
    );

    if (head != 'hw_hijab') _hair(canvas, hair, hairC);
    _beard(canvas, _get('beard', 'beard_none'), hairC);
    _headwear(canvas, head, cloth);
    canvas.restore();

    // frame
    final frame = cosmeticColors[_get('frame', 'frame_none')];
    canvas.drawCircle(
      center,
      48,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = frame == null ? 1.2 : 3.2
        ..color = frame ?? rankColor(rank).withValues(alpha: 0.7),
    );
    if (_get('frame', '') == 'frame_founder') {
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        canvas.drawCircle(Offset(50 + 48 * math.cos(a), 50 + 48 * math.sin(a)), 1.8, Paint()..color = frame!);
      }
    }
  }

  void _scenery(Canvas canvas) {
    final bg = _get('background', 'bg_night');
    final p = Paint();
    switch (bg) {
      case 'bg_city':
        p.color = const Color(0xFF283060);
        for (final (x, h) in [(8.0, 22.0), (20.0, 32.0), (34.0, 18.0), (66.0, 26.0), (78.0, 36.0), (90.0, 20.0)]) {
          canvas.drawRect(Rect.fromLTWH(x, 98 - h - 30, 10, h + 30), p);
        }
      case 'bg_hills':
        p.color = const Color(0xFF3B2C55);
        canvas.drawPath(Path()..moveTo(0, 70)..quadraticBezierTo(30, 45, 55, 66)..quadraticBezierTo(78, 50, 100, 64)..lineTo(100, 100)..lineTo(0, 100)..close(), p);
      case 'bg_gate':
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 40), width: 70, height: 80),
            Paint()..shader = const RadialGradient(colors: [Color(0xFF3BE8FF), Color(0x003BE8FF)]).createShader(Rect.fromCenter(center: const Offset(50, 40), width: 70, height: 80)));
      case 'bg_void':
        p.color = const Color(0xFF9B5CFF);
        for (var i = 0; i < 14; i++) {
          canvas.drawCircle(Offset((i * 37) % 100, (i * 53) % 100), 0.8, p);
        }
      default:
        p.color = Colors.white.withValues(alpha: 0.5);
        for (var i = 0; i < 9; i++) {
          canvas.drawCircle(Offset((i * 41 + 7) % 100, (i * 29 + 5) % 45), 0.6, p);
        }
    }
  }

  void _body(Canvas canvas, String outfit, Color cloth, Color skin) {
    final torso = Path()
      ..moveTo(18, 100)
      ..quadraticBezierTo(20, 66, 36, 61)
      ..lineTo(64, 61)
      ..quadraticBezierTo(80, 66, 82, 100)
      ..close();
    final p = Paint()..color = outfit == 'out_armor' ? const Color(0xFF1A1C28) : cloth;
    if (outfit == 'out_tank') {
      canvas.drawPath(torso, Paint()..color = skin);
      canvas.drawPath(
          Path()
            ..moveTo(34, 100)
            ..lineTo(38, 62)
            ..lineTo(44, 62)
            ..quadraticBezierTo(50, 70, 56, 62)
            ..lineTo(62, 62)
            ..lineTo(66, 100)
            ..close(),
          p);
      return;
    }
    canvas.drawPath(torso, p);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _shade(cloth, -0.3);
    switch (outfit) {
      case 'out_kurta' || 'out_shalwar':
        canvas.drawLine(const Offset(50, 62), const Offset(50, 80), line);
        for (final y in [66.0, 71.0, 76.0]) {
          canvas.drawCircle(Offset(50, y), 0.9, Paint()..color = _shade(cloth, -0.35));
        }
        if (outfit == 'out_shalwar') {
          canvas.drawPath(Path()..moveTo(42, 61)..lineTo(50, 66)..lineTo(58, 61), line);
        } else {
          canvas.drawRect(const Rect.fromLTRB(45, 59, 55, 62), Paint()..color = cloth);
        }
      case 'out_abaya':
        canvas.drawPath(Path()..moveTo(36, 61)..quadraticBezierTo(50, 70, 64, 61), line);
        canvas.drawLine(const Offset(50, 66), const Offset(50, 100), line);
      case 'out_hoodie':
        canvas.drawPath(Path()..moveTo(40, 61)..quadraticBezierTo(50, 72, 60, 61), line);
        canvas.drawLine(const Offset(46, 66), const Offset(46, 74), line);
        canvas.drawLine(const Offset(54, 66), const Offset(54, 74), line);
      case 'out_track':
        canvas.drawLine(const Offset(50, 62), const Offset(50, 100), line);
        final stripe = Paint()
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: 0.7);
        canvas.drawLine(const Offset(26, 76), const Offset(22, 100), stripe);
        canvas.drawLine(const Offset(74, 76), const Offset(78, 100), stripe);
      case 'out_waistcoat':
        canvas.drawPath(Path()..moveTo(36, 61)..lineTo(50, 82)..lineTo(64, 61)..close(), Paint()..color = const Color(0xFFE8ECF2));
        canvas.drawLine(const Offset(50, 82), const Offset(50, 100), line);
      case 'out_coat':
        canvas.drawPath(Path()..moveTo(38, 61)..lineTo(50, 84)..lineTo(62, 61), line..strokeWidth = 2);
        canvas.drawPath(Path()..moveTo(36, 58)..lineTo(40, 66)..lineTo(44, 60)..close(), Paint()..color = _shade(cloth, -0.25));
        canvas.drawPath(Path()..moveTo(64, 58)..lineTo(60, 66)..lineTo(56, 60)..close(), Paint()..color = _shade(cloth, -0.25));
      case 'out_armor':
        final glow = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF9B5CFF);
        canvas.drawPath(Path()..moveTo(30, 72)..lineTo(50, 80)..lineTo(70, 72), glow);
        canvas.drawPath(Path()..moveTo(32, 84)..lineTo(50, 92)..lineTo(68, 84), glow);
        canvas.drawCircle(const Offset(26, 68), 6, Paint()..color = const Color(0xFF2A2D40));
        canvas.drawCircle(const Offset(74, 68), 6, Paint()..color = const Color(0xFF2A2D40));
      default: // t-shirt
        canvas.drawPath(Path()..moveTo(43, 61)..quadraticBezierTo(50, 67, 57, 61), line);
    }
  }

  void _hair(Canvas canvas, String hair, Color c) {
    final p = Paint()..color = c;
    switch (hair) {
      case 'hair_none':
        return;
      case 'hair_buzz':
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: const Offset(50, 38), width: 29, height: 30), math.pi, math.pi), p..color = c.withValues(alpha: 0.55));
      case 'hair_curly':
        for (final o in [const Offset(40, 28), const Offset(46, 25), const Offset(53, 25), const Offset(59, 28), const Offset(37, 34), const Offset(63, 34)]) {
          canvas.drawCircle(o, 5.5, p);
        }
      case 'hair_spiky':
        canvas.drawPath(
            Path()
              ..moveTo(35, 38)
              ..lineTo(37, 22)
              ..lineTo(42, 30)
              ..lineTo(46, 18)
              ..lineTo(50, 28)
              ..lineTo(55, 18)
              ..lineTo(58, 29)
              ..lineTo(63, 22)
              ..lineTo(65, 38)
              ..close(),
            p);
      case 'hair_swept':
        canvas.drawPath(Path()..moveTo(35, 38)..quadraticBezierTo(38, 20, 58, 21)..quadraticBezierTo(68, 24, 65, 38)..quadraticBezierTo(55, 28, 35, 38), p);
      default: // short, long, bun share a fringe
        canvas.drawPath(Path()..moveTo(35, 39)..quadraticBezierTo(34, 22, 50, 23)..quadraticBezierTo(66, 22, 65, 39)..quadraticBezierTo(58, 30, 44, 31)..quadraticBezierTo(38, 33, 35, 39), p);
    }
  }

  void _beard(Canvas canvas, String beard, Color c) {
    if (beard == 'beard_none') return;
    final p = Paint()..color = c.withValues(alpha: beard == 'beard_stubble' ? 0.35 : 1);
    final depth = beard == 'beard_full' ? 64.0 : 58.0;
    canvas.drawPath(
      Path()
        ..moveTo(36.5, 42)
        ..quadraticBezierTo(37, depth, 50, depth)
        ..quadraticBezierTo(63, depth, 63.5, 42)
        ..lineTo(61, 44)
        ..quadraticBezierTo(58, 51, 50, 51)
        ..quadraticBezierTo(42, 51, 39, 44)
        ..close(),
      p,
    );
  }

  void _headwear(Canvas canvas, String hw, Color cloth) {
    switch (hw) {
      case 'hw_topi':
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: const Offset(50, 29), width: 26, height: 16), math.pi, math.pi), Paint()..color = const Color(0xFFF2F2F2));
        canvas.drawRect(const Rect.fromLTRB(37, 27, 63, 29.5), Paint()..color = const Color(0xFFDADADA));
      case 'hw_cap':
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: const Offset(50, 31), width: 31, height: 20), math.pi, math.pi), Paint()..color = cloth);
        canvas.drawRRect(RRect.fromLTRBR(48, 29, 72, 33, const Radius.circular(2)), Paint()..color = _shade(cloth, -0.2));
      case 'hw_beanie':
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: const Offset(50, 32), width: 32, height: 26), math.pi, math.pi), Paint()..color = cloth);
        canvas.drawRect(const Rect.fromLTRB(34, 30, 66, 35), Paint()..color = _shade(cloth, -0.2));
      case 'hw_hood':
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: const Offset(50, 36), width: 38, height: 34), math.pi, math.pi), Paint()..color = const Color(0xFF1E2233));
    }
  }

  Color _shade(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.c != c || old.rank != rank || old.pal != pal;
}
