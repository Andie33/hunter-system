import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_gate.dart';
import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/system_panel.dart';
import '../../../core/widgets/xp_bar.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../domain/questions.dart';
import 'awakening_reveal.dart';

typedef AwakeningSubmit = Future<AwakeningResult> Function(Map<String, int> answers, String goal, bool deen);

/// Intro → 12 questions → main goal → Deen opt-in → scan → reveal.
class AwakeningScreen extends ConsumerStatefulWidget {
  const AwakeningScreen({super.key, this.submitOverride, this.onFinished});

  /// Used by the dev preview to run the flow without touching the database.
  final AwakeningSubmit? submitOverride;
  final VoidCallback? onFinished;

  @override
  ConsumerState<AwakeningScreen> createState() => _AwakeningScreenState();
}

enum _Step { intro, questions, goal, deen, scanning, reveal }

class _AwakeningScreenState extends ConsumerState<AwakeningScreen> {
  _Step _step = _Step.intro;
  int _q = 0;
  final Map<String, int> _answers = {};
  String? _goal;
  final _customGoal = TextEditingController();
  bool _deen = false;
  AwakeningResult? _result;
  String? _error;

  @override
  void dispose() {
    _customGoal.dispose();
    super.dispose();
  }

  void _tap() => ref.read(feedbackProvider.notifier).play(Fx.tap);

  void _answer(int score) {
    _tap();
    setState(() => _answers[awakeningQuestions[_q].code] = score);
    Future.delayed(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() {
        if (_q < awakeningQuestions.length - 1) {
          _q++;
        } else {
          _step = _Step.goal;
        }
      });
    });
  }

  void _back() {
    _tap();
    setState(() {
      switch (_step) {
        case _Step.questions:
          if (_q > 0) {
            _q--;
          } else {
            _step = _Step.intro;
          }
        case _Step.goal:
          _step = _Step.questions;
        case _Step.deen:
          _step = _Step.goal;
        default:
          break;
      }
    });
  }

  String get _goalText => _goal == 'custom' ? _customGoal.text.trim() : (_goal ?? '');

  Future<void> _submit() async {
    setState(() {
      _step = _Step.scanning;
      _error = null;
    });
    ref.read(feedbackProvider.notifier).play(Fx.scan);
    final submit = widget.submitOverride ??
        (a, g, d) => ref.read(gameRepositoryProvider).completeAwakening(answers: a, mainGoal: g, deenEnabled: d);
    try {
      // Let the scan animation breathe for a moment even on fast connections.
      final results = await Future.wait([
        submit(Map.of(_answers), _goalText, _deen),
        Future<void>.delayed(const Duration(milliseconds: 2600)),
      ]);
      if (!mounted) return;
      setState(() {
        _result = results.first as AwakeningResult;
        _step = _Step.reveal;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'The System could not complete your Awakening. Check your connection and try again.';
        _step = _Step.deen;
      });
    }
  }

  Future<void> _finish() async {
    if (widget.onFinished != null) {
      widget.onFinished!();
      return;
    }
    ref.invalidate(dashboardProvider);
    await ref.read(appGateProvider).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final showBack = _step == _Step.questions || _step == _Step.goal || _step == _Step.deen;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: showBack ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: _back) : null,
        title: const Text('AWAKENING', style: TextStyle(letterSpacing: 4, fontSize: 15)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: KeyedSubtree(key: ValueKey('$_step$_q'), child: _body()),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_step) {
      case _Step.intro:
        return _Intro(
          name: ref.read(appGateProvider).profile?.displayName,
          onStart: () {
            ref.read(feedbackProvider.notifier).play(Fx.open);
            setState(() => _step = _Step.questions);
          },
        );
      case _Step.questions:
        final q = awakeningQuestions[_q];
        return ListView(padding: const EdgeInsets.all(20), children: [
          Row(children: [
            Text('${_q + 1} / ${awakeningQuestions.length}', style: TextStyle(color: HsColors.textDim)),
            const SizedBox(width: 12),
            Expanded(child: XpBar(value: (_q + 1) / awakeningQuestions.length, height: 6)),
          ]),
          const SizedBox(height: 28),
          Text(statNames[q.stat]!.toUpperCase(),
              style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontSize: 12)),
          const SizedBox(height: 8),
          Text(q.text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.3)),
          const SizedBox(height: 24),
          for (var i = 0; i < q.options.length; i++)
            _OptionCard(text: q.options[i], selected: _answers[q.code] == i, onTap: () => _answer(i)),
        ]);
      case _Step.goal:
        return ListView(padding: const EdgeInsets.all(20), children: [
          const SystemPanel(
            child: Text('Why did you start? The System will remind you of this when it gets hard.',
                textAlign: TextAlign.center),
          ),
          const SizedBox(height: 20),
          for (final g in mainGoals)
            _OptionCard(text: g, selected: _goal == g, onTap: () {
              _tap();
              setState(() => _goal = g);
            }),
          _OptionCard(
            text: 'Something else…',
            selected: _goal == 'custom',
            onTap: () {
              _tap();
              setState(() => _goal = 'custom');
            },
          ),
          if (_goal == 'custom')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextField(
                controller: _customGoal,
                maxLength: 200,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'In your own words'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _goalText.isEmpty
                ? null
                : () {
                    _tap();
                    setState(() => _step = _Step.deen);
                  },
            child: const Text('NEXT'),
          ),
        ]);
      case _Step.deen:
        return ListView(padding: const EdgeInsets.all(20), children: [
          SystemPanel(
            title: 'PRIVATE DEEN TRACKER',
            accent: HsColors.gold,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                'An optional, fully private space for Salah, Quran, adhkar, tasbeeh and fasting.',
                style: TextStyle(height: 1.5),
              ),
              const SizedBox(height: 12),
              for (final line in const [
                'Only you can ever see it',
                'Never on your profile, leaderboards or feed',
                'Never affects your level, rank or class',
                'No penalties. Supportive reminders only',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.lock_outline, size: 16, color: HsColors.gold),
                    const SizedBox(width: 8),
                    Expanded(child: Text(line, style: TextStyle(color: HsColors.textDim))),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            value: _deen,
            onChanged: (v) {
              _tap();
              setState(() => _deen = v);
            },
            title: const Text('Enable the Deen tracker'),
            subtitle: const Text('You can change this later in Settings.'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: HsColors.danger)),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _submit, child: const Text('COMPLETE AWAKENING')),
        ]);
      case _Step.scanning:
        return const _Scanning();
      case _Step.reveal:
        return AwakeningReveal(result: _result!, onEnter: _finish);
    }
  }
}

class _Intro extends StatefulWidget {
  const _Intro({required this.name, required this.onStart});
  final String? name;
  final VoidCallback onStart;

  @override
  State<_Intro> createState() => _IntroState();
}

class _IntroState extends State<_Intro> {
  late final _lines = [
    'Player detected: ${widget.name ?? 'Unknown'}.',
    'You have been selected to Awaken.',
    'Answer 12 questions honestly.',
    'The System will measure your current strength.',
    'Jhoot mat bolna. Only you lose if you lie.',
  ];
  int _shown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 750), (t) {
      if (_shown >= _lines.length) {
        t.cancel();
      } else {
        setState(() => _shown++);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 24),
      SystemPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < _lines.length; i++)
            AnimatedOpacity(
              opacity: i < _shown ? 1 : 0,
              duration: const Duration(milliseconds: 400),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text('> ${_lines[i]}',
                    style: TextStyle(
                      height: 1.4,
                      color: i == _lines.length - 1 ? HsColors.gold : HsColors.text,
                    )),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 32),
      AnimatedOpacity(
        opacity: _shown >= _lines.length ? 1 : 0.3,
        duration: const Duration(milliseconds: 400),
        child: FilledButton(
          onPressed: _shown >= _lines.length ? widget.onStart : null,
          child: const Text('BEGIN AWAKENING'),
        ),
      ),
    ]);
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.text, required this.selected, required this.onTap});
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? HsColors.cyan.withValues(alpha: 0.12) : HsColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? HsColors.cyan : HsColors.surfaceHigh),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Text(text, style: TextStyle(fontSize: 16, color: selected ? HsColors.cyan : HsColors.text)),
          ),
        ),
      ),
    );
  }
}

class _Scanning extends StatefulWidget {
  const _Scanning();

  @override
  State<_Scanning> createState() => _ScanningState();
}

class _ScanningState extends State<_Scanning> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 180,
          height: 180,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(painter: _ScanPainter(_c.value)),
          ),
        ),
        const SizedBox(height: 28),
        Text('ANALYZING PLAYER…',
            style: TextStyle(color: HsColors.cyan, letterSpacing: 4, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text('Measuring strength, mind and discipline', style: TextStyle(color: HsColors.textDim)),
      ]),
    );
  }
}

class _ScanPainter extends CustomPainter {
  _ScanPainter(this.t);
  final HsPalette pal = HsColors.current;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = HsColors.violet.withValues(alpha: 0.6);
    canvas.drawCircle(c, r - 4, ring);
    canvas.drawCircle(c, r * 0.6, ring..color = HsColors.cyan.withValues(alpha: 0.35));
    final sweep = Paint()
      ..shader = SweepGradient(
        colors: [Colors.transparent, HsColors.cyan.withValues(alpha: 0.55)],
        transform: GradientRotation(t * 6.2832),
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r - 6, sweep);
    final y = size.height * t;
    canvas.drawLine(Offset(0, y), Offset(size.width, y),
        Paint()
          ..color = HsColors.cyan
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.t != t || old.pal != pal;
}
