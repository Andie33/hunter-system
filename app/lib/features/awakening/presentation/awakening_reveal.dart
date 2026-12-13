import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/rank_badge.dart';
import '../../game/domain/models.dart';
import '../../game/presentation/reward_presenter.dart';

/// Dramatic reveal: stats appear one by one, then overall rank, then class.
class AwakeningReveal extends ConsumerStatefulWidget {
  const AwakeningReveal({super.key, required this.result, required this.onEnter});
  final AwakeningResult result;
  final VoidCallback onEnter;

  @override
  ConsumerState<AwakeningReveal> createState() => _AwakeningRevealState();
}

class _AwakeningRevealState extends ConsumerState<AwakeningReveal> {
  int _shown = 0; // stats revealed
  bool _rank = false, _class = false, _done = false;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    final fx = ref.read(feedbackProvider.notifier);
    fx.play(Fx.reveal);
    final n = widget.result.stats.length;
    for (var i = 0; i < n; i++) {
      _timers.add(Timer(Duration(milliseconds: 700 + i * 260), () {
        fx.play(Fx.tap);
        setState(() => _shown = i + 1);
      }));
    }
    final t0 = 700 + n * 260 + 400;
    _timers
      ..add(Timer(Duration(milliseconds: t0), () {
        fx.play(Fx.rankup);
        setState(() => _rank = true);
      }))
      ..add(Timer(Duration(milliseconds: t0 + 1300), () {
        fx.play(Fx.levelup);
        setState(() => _class = true);
      }))
      ..add(Timer(Duration(milliseconds: t0 + 2300), () => setState(() => _done = true)));
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final names = ref.watch(classNamesProvider).value ?? const <String, String>{};
    final className = r.classCode == null ? '—' : (names[r.classCode] ?? r.classCode!);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
      const Center(
        child: Text('AWAKENING COMPLETE',
            style: TextStyle(color: HsColors.cyan, letterSpacing: 4, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 18),
      for (var i = 0; i < r.stats.length; i++)
        AnimatedOpacity(
          opacity: i < _shown ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: AnimatedSlide(
            offset: i < _shown ? Offset.zero : const Offset(-0.1, 0),
            duration: const Duration(milliseconds: 300),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                SizedBox(
                  width: 44,
                  child: Text(r.stats[i].stat,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: HsColors.textDim)),
                ),
                Expanded(child: Text(statNames[r.stats[i].stat] ?? '')),
                Text('Lv ${r.stats[i].level}', style: const TextStyle(color: HsColors.textDim)),
                const SizedBox(width: 12),
                RankBadge(rank: r.stats[i].rank, size: 30),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 20),
      AnimatedScale(
        scale: _rank ? 1 : 0.6,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: _rank ? 1 : 0,
          duration: const Duration(milliseconds: 400),
          child: Column(children: [
            const Text('HUNTER RANK', style: TextStyle(color: HsColors.textDim, letterSpacing: 3)),
            const SizedBox(height: 10),
            RankBadge(rank: r.overallRank, size: 96),
            const SizedBox(height: 8),
            Text('Hunter Level ${r.hunterLevel}', style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      const SizedBox(height: 22),
      AnimatedOpacity(
        opacity: _class ? 1 : 0,
        duration: const Duration(milliseconds: 600),
        child: Column(children: [
          const Text('CLASS ASSIGNED', style: TextStyle(color: HsColors.textDim, letterSpacing: 3)),
          const SizedBox(height: 6),
          Text(className,
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: HsColors.violet,
                shadows: [Shadow(color: HsColors.violet.withValues(alpha: 0.8), blurRadius: 20)],
              )),
          const SizedBox(height: 4),
          const Text('Based on your two strongest stats. It can change as you grow.',
              textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 28),
      AnimatedOpacity(
        opacity: _done ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: FilledButton(onPressed: _done ? widget.onEnter : null, child: const Text('ENTER THE SYSTEM')),
      ),
    ]);
  }
}
