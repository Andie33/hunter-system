import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/system_panel.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/today.dart';
import '../../game/presentation/reward_presenter.dart';
import '../../../core/widgets/motion.dart';

/// Pomodoro-style focus timer. The server records the start time and refuses to
/// finish a session early, so the reward can't be faked by changing the phone clock.
class FocusTab extends ConsumerWidget {
  const FocusTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    return today.when(
      loading: () => const HsLoader(),
      error: (_, _) => Center(
        child: TextButton(onPressed: () => refreshGame(ref), child: const Text('Could not load. Tap to retry.')),
      ),
      data: (t) => t.activeFocus == null ? _FocusSetup(today: t) : _FocusRunning(today: t, session: t.activeFocus!),
    );
  }
}

class _FocusSetup extends ConsumerStatefulWidget {
  const _FocusSetup({required this.today});
  final Today today;

  @override
  ConsumerState<_FocusSetup> createState() => _FocusSetupState();
}

class _FocusSetupState extends ConsumerState<_FocusSetup> {
  int _minutes = 25;
  final _label = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await ref.read(gameRepositoryProvider).startFocus(_minutes, _label.text.trim());
      ref.read(feedbackProvider.notifier).play(Fx.open);
      refreshGame(ref);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not start. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final openFocusQuests =
        widget.today.quests.where((q) => q.verification == 'focus' && !q.done).toList();
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SystemPanel(
        title: 'FOCUS',
        child: Text('Phone face down. One task. The System is timing you.', textAlign: TextAlign.center),
      ),
      const SizedBox(height: 24),
      Text('DURATION', style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in const [15, 25, 45, 60, 90])
          ChoiceChip(label: Text('$m min'), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
      ]),
      const SizedBox(height: 18),
      TextField(
        controller: _label,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'What are you working on? (optional)'),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _busy ? null : _start,
        child: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text('START $_minutes MINUTES'),
      ),
      const SizedBox(height: 20),
      const SizedBox(height: 4),
      OutlinedButton.icon(
        icon: const Icon(Icons.groups),
        label: const Text('CO-FOCUS RAID WITH FRIENDS'),
        onPressed: () => context.push('/raid'),
      ),
      const SizedBox(height: 16),
      Text('Focus today: ${widget.today.focusMinutesToday} min  ·  2 XP per minute (Intelligence)',
          textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 12)),
      if (openFocusQuests.isNotEmpty) ...[
        const SizedBox(height: 20),
        for (final q in openFocusQuests)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Quest: ${q.title}  (${q.progress}/${q.target} min)',
                textAlign: TextAlign.center, style: TextStyle(color: HsColors.cyan, fontSize: 13)),
          ),
      ],
    ]);
  }
}

class _FocusRunning extends ConsumerStatefulWidget {
  const _FocusRunning({required this.today, required this.session});
  final Today today;
  final FocusSession session;

  @override
  ConsumerState<_FocusRunning> createState() => _FocusRunningState();
}

class _FocusRunningState extends ConsumerState<_FocusRunning> {
  Timer? _tick;
  bool _claiming = false;
  bool _autoClaimed = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_remaining == Duration.zero && !_autoClaimed) {
        _autoClaimed = true;
        _claim();
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _remaining {
    final r = widget.session.endsAt.difference(widget.today.serverNow);
    return r.isNegative ? Duration.zero : r;
  }

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final awards = await ref.read(gameRepositoryProvider).finishFocus(widget.session.id);
      if (mounted) await presentRewards(context, ref, awards);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not finished yet, or no connection. Try again in a moment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _claiming = false);
      refreshGame(ref);
    }
  }

  Future<void> _abandon() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Give up this session?'),
        content: const Text('You will not get any XP for it. Koi baat nahi, try a shorter one next time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('KEEP GOING')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('GIVE UP', style: TextStyle(color: HsColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(gameRepositoryProvider).abandonFocus(widget.session.id);
    refreshGame(ref);
  }

  @override
  Widget build(BuildContext context) {
    final total = Duration(minutes: widget.session.plannedMin);
    final rem = _remaining;
    final done = rem == Duration.zero;
    final mm = rem.inMinutes.toString().padLeft(2, '0');
    final ss = (rem.inSeconds % 60).toString().padLeft(2, '0');
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 12),
      if (widget.session.label != null)
        Text(widget.session.label!,
            textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 15)),
      const SizedBox(height: 20),
      Center(
        child: SizedBox(
          width: 240,
          height: 240,
          child: CustomPaint(
            painter: _RingPainter(1 - rem.inSeconds / max(total.inSeconds, 1)),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(done ? 'DONE' : '$mm:$ss',
                    style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: 2)),
                Text('${widget.session.plannedMin} MIN FOCUS',
                    style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12)),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 32),
      if (widget.session.label == 'Co-focus raid')
        FilledButton(onPressed: () => context.push('/raid'), child: const Text('OPEN RAID'))
      else if (done)
        FilledButton(
          onPressed: _claiming ? null : _claim,
          child: _claiming
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('CLAIM REWARD'),
        )
      else ...[
        Text('Stay on task. You can leave the app; the timer keeps running.',
            textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
        const SizedBox(height: 20),
        TextButton(
          onPressed: _abandon,
          child: Text('Give up', style: TextStyle(color: HsColors.danger)),
        ),
      ],
    ]);
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);
  final HsPalette pal = HsColors.current;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = HsColors.surfaceHigh);
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(rect, -pi / 2, 2 * pi * progress.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = HsColors.cyan
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 4));
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.pal != pal;
}
