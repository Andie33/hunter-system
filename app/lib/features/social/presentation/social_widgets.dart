import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../rewards/presentation/avatar_view.dart';
import '../data/social_repository.dart';

/// Small "BOT" label: bots are always clearly marked.
class BotChip extends StatelessWidget {
  const BotChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: HsColors.textDim.withValues(alpha: 0.7)),
        ),
        child: Text('BOT', style: TextStyle(color: HsColors.textDim, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1)),
      );
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.player, this.size = 40});
  final PlayerCard player;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
        child: AvatarView(config: player.avatar, rank: player.rank, size: size, dusty: player.dusty),
      );
}

/// Name + BOT label + rank colour, one line.
class PlayerName extends StatelessWidget {
  const PlayerName({super.key, required this.player, this.style, this.suffix});
  final PlayerCard player;
  final TextStyle? style;
  final String? suffix;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Text(
            suffix == null ? player.name : '${player.name}$suffix',
            overflow: TextOverflow.ellipsis,
            style: style ?? const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        if (player.isBot) const BotChip(),
      ]);
}

/// "Lv 12 · D · Forgemaster" (+ "idle 4d" when dusty).
String playerLine(PlayerCard p) => [
      'Lv ${p.level}',
      'Rank ${p.rank}',
      if (p.className != null) p.className!,
      if (p.dusty) 'idle ${p.inactiveDays}d',
    ].join(' · ');

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

/// Two-sided bar: my share vs theirs.
class VersusBar extends StatelessWidget {
  const VersusBar({super.key, required this.mine, required this.theirs, Color? color}) : _color = color;
  final int mine, theirs;
  final Color? _color;
  Color get color => _color ?? HsColors.cyan;

  @override
  Widget build(BuildContext context) {
    final total = mine + theirs;
    final f = total == 0 ? 0.5 : mine / total;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: (f * 1000).round().clamp(1, 999), child: ColoredBox(color: color)),
          Expanded(flex: ((1 - f) * 1000).round().clamp(1, 999), child: ColoredBox(color: HsColors.danger)),
        ]),
      ),
    );
  }
}

String errorText(Object e) {
  final s = e.toString();
  final m = RegExp(r'message: ([^,]+)').firstMatch(s);
  return m?.group(1) ?? s;
}
