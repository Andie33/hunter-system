import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../game/data/game_repository.dart';
import '../../game/presentation/reward_presenter.dart';
import '../data/gym_repository.dart';
import '../domain/gym.dart';

class _Block {
  _Block(this.ex, this.sets, {this.target});
  final Exercise ex;
  final List<LoggedSet> sets;
  final String? target; // e.g. "3 x 8-10"
  String? hint;
}

/// Workout logger: tick each set as you finish it, then FINISH to save and earn STR XP.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key, this.programCode, this.day});
  final String? programCode;
  final ProgramDay? day;

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  final _blocks = <_Block>[];
  final _started = DateTime.now();
  late final Timer _tick;
  bool _warmup = true;
  bool _saving = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    _init();
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final all = await ref.read(exercisesProvider.future);
    final byCode = {for (final e in all) e.code: e};
    for (final p in widget.day?.exercises ?? const <PlannedExercise>[]) {
      final ex = byCode[p.exercise];
      if (ex == null) continue;
      final b = _Block(ex, [for (var i = 0; i < p.sets; i++) LoggedSet(reps: p.repsLow, weight: 0)],
          target: '${p.sets} x ${p.repsLow}-${p.repsHigh}');
      _blocks.add(b);
      _prefill(b, repsHigh: p.repsHigh);
    }
    if (mounted) setState(() => _loaded = true);
  }

  /// Fill weights from last time and suggest progression.
  Future<void> _prefill(_Block b, {int? repsHigh}) async {
    try {
      final last = await ref.read(gymRepositoryProvider).lastSets(b.ex.code);
      if (last.isEmpty || !mounted) return;
      final topW = last.map((s) => s.$2).reduce((a, c) => a > c ? a : c);
      final topR = last.map((s) => s.$1).reduce((a, c) => a > c ? a : c);
      final allHit = repsHigh != null && last.every((s) => s.$1 >= repsHigh);
      setState(() {
        for (final s in b.sets) {
          if (!s.done) s.weight = topW;
        }
        b.hint = b.ex.bodyweight
            ? 'Last time: best set $topR reps. Try ${topR + 1}.'
            : allHit
                ? 'Last: ${last.length} sets @ ${_kg(topW)}. You hit the top of the range: try ${_kg(topW + 2.5)}.'
                : 'Last: ${last.length} sets @ ${_kg(topW)} (best $topR reps).';
      });
    } catch (_) {/* hint is optional */}
  }

  String _kg(double w) => '${w % 1 == 0 ? w.toInt() : w} kg';

  Future<void> _addExercise() async {
    final all = await ref.read(exercisesProvider.future);
    if (!mounted) return;
    final ex = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HsColors.surface,
      builder: (_) => _ExercisePicker(all: all),
    );
    if (ex == null) return;
    final b = _Block(ex, [LoggedSet(reps: ex.bodyweight ? 10 : 8, weight: 0)]);
    setState(() => _blocks.add(b));
    _prefill(b);
  }

  void _tooHeavy(_Block b) {
    setState(() {
      for (final s in b.sets) {
        if (!s.done && s.weight > 0) s.weight = ((s.weight * 0.9) / 2.5).round() * 2.5;
      }
      b.hint = 'Weight lowered 10%. Good form first, ego later.';
    });
  }

  int get _doneSets => _blocks.fold(0, (n, b) => n + b.sets.where((s) => s.done).length);

  Future<void> _finish() async {
    final sets = [
      for (final b in _blocks)
        for (final s in b.sets.where((s) => s.done && s.reps > 0)) (exercise: b.ex.code, reps: s.reps, weight: s.weight),
    ];
    if (sets.isEmpty) return;
    setState(() => _saving = true);
    try {
      final minutes = DateTime.now().difference(_started).inMinutes.clamp(1, 240);
      final r = await ref.read(gymRepositoryProvider).logWorkout(
            sets: sets,
            minutes: minutes,
            programCode: widget.programCode,
            dayIndex: widget.day?.index,
            title: widget.day?.name,
          );
      ref.invalidate(gymProvider);
      refreshGame(ref);
      if (!mounted) return;
      if (r.prs.isNotEmpty) {
        ref.read(feedbackProvider.notifier).play(Fx.rankup);
        await showSystemDialog(context,
            title: 'NEW PERSONAL RECORD',
            accent: HsColors.gold,
            body: Text('${r.prs.join('\n')}\n\nYou are stronger than you were. +25 XP each.',
                textAlign: TextAlign.center, style: const TextStyle(height: 1.5)));
      }
      if (!mounted) return;
      if (r.awards.isEmpty) {
        await showSystemDialog(context,
            body: const Text('Workout saved. You already earned gym XP twice today.', textAlign: TextAlign.center));
      } else {
        await presentRewards(context, ref, r.awards);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Check your connection.')));
      }
    }
  }

  Future<bool> _confirmLeave() async {
    if (_doneSets == 0) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Discard this workout?'),
        content: const Text('Your ticked sets will not be saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('KEEP GOING')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('DISCARD')),
        ],
      ),
    );
    return leave == true;
  }

  @override
  Widget build(BuildContext context) {
    final el = DateTime.now().difference(_started);
    final clock = '${el.inMinutes.toString().padLeft(2, '0')}:${(el.inSeconds % 60).toString().padLeft(2, '0')}';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.day?.name ?? 'Workout'),
          actions: [
            Center(child: Text(clock, style: const TextStyle(color: HsColors.cyan, fontFeatures: [FontFeature.tabularFigures()]))),
            const SizedBox(width: 16),
          ],
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
                if (_warmup)
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: HsColors.gold.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: HsColors.gold.withValues(alpha: 0.5)),
                    ),
                    child: Row(children: [
                      const Icon(Icons.local_fire_department_outlined, color: HsColors.gold, size: 20),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('Warm up first: 5 minutes light cardio, then 1-2 light sets of your first lift.',
                            style: TextStyle(fontSize: 13)),
                      ),
                      IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _warmup = false)),
                    ]),
                  ),
                for (final b in _blocks) _blockCard(b),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _addExercise,
                  icon: const Icon(Icons.add),
                  label: const Text('Add exercise'),
                ),
              ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _doneSets == 0 || _saving ? null : _finish,
              child: Text(_saving ? 'SAVING...' : _doneSets == 0 ? 'TICK A SET TO FINISH' : 'FINISH  ·  $_doneSets SETS'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _blockCard(_Block b) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
      decoration: BoxDecoration(
        color: HsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HsColors.cyan.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.ex.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${muscleNames[b.ex.muscle]}${b.target == null ? '' : ' · target ${b.target}'}',
                  style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
            ]),
          ),
          PopupMenuButton<String>(
            color: HsColors.surfaceHigh,
            onSelected: (v) => v == 'heavy' ? _tooHeavy(b) : setState(() => _blocks.remove(b)),
            itemBuilder: (_) => [
              if (!b.ex.bodyweight) const PopupMenuItem(value: 'heavy', child: Text('Too heavy? Lower 10%')),
              const PopupMenuItem(value: 'remove', child: Text('Remove exercise')),
            ],
          ),
        ]),
        if (b.hint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(b.hint!, style: const TextStyle(color: HsColors.cyan, fontSize: 12)),
          ),
        for (var i = 0; i < b.sets.length; i++) _setRow(b, i),
        TextButton.icon(
          onPressed: () => setState(() {
            final last = b.sets.isEmpty ? null : b.sets.last;
            b.sets.add(LoggedSet(reps: last?.reps ?? 8, weight: last?.weight ?? 0));
          }),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add set'),
        ),
      ]),
    );
  }

  Widget _setRow(_Block b, int i) {
    final s = b.sets[i];
    return Opacity(
      opacity: s.done ? 0.6 : 1,
      child: Row(children: [
        SizedBox(width: 28, child: Text('${i + 1}', style: const TextStyle(color: HsColors.textDim))),
        _Stepper(
          value: s.reps.toDouble(),
          step: 1,
          suffix: 'reps',
          onChanged: (v) => setState(() => s.reps = v.round().clamp(1, 100)),
        ),
        const SizedBox(width: 6),
        _Stepper(
          value: s.weight,
          step: 2.5,
          suffix: b.ex.bodyweight ? '+kg' : 'kg',
          onChanged: (v) => setState(() => s.weight = v.clamp(0, 500).toDouble()),
        ),
        const Spacer(),
        IconButton(
          icon: Icon(s.done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: s.done ? HsColors.cyan : HsColors.textDim),
          onPressed: () {
            setState(() => s.done = !s.done);
            if (s.done) ref.read(feedbackProvider.notifier).play(Fx.tap);
          },
        ),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.step, required this.suffix, required this.onChanged});
  final double value, step;
  final String suffix;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = value % 1 == 0 ? '${value.toInt()}' : value.toStringAsFixed(1);
    return Container(
      decoration: BoxDecoration(color: HsColors.surfaceHigh, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          onTap: () => onChanged((value - step).clamp(0, 9999).toDouble()),
          child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.remove, size: 16)),
        ),
        GestureDetector(
          onTap: () async {
            final c = TextEditingController(text: label);
            final v = await showDialog<double>(
              context: context,
              builder: (context) => AlertDialog(
                backgroundColor: HsColors.surface,
                content: TextField(
                  controller: c,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(suffixText: suffix),
                ),
                actions: [TextButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text)), child: const Text('OK'))],
              ),
            );
            if (v != null) onChanged(v);
          },
          child: SizedBox(
            width: 58,
            child: Text('$label $suffix', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
          ),
        ),
        InkWell(
          onTap: () => onChanged(value + step),
          child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.add, size: 16)),
        ),
      ]),
    );
  }
}

class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker({required this.all});
  final List<Exercise> all;

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.all
        .where((e) => _q.isEmpty || e.name.toLowerCase().contains(_q) || (muscleNames[e.muscle] ?? '').toLowerCase().contains(_q))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            autofocus: false,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search exercise or muscle'),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final e = list[i];
              final header = i == 0 || list[i - 1].muscle != e.muscle;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (header && _q.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(muscleNames[e.muscle]!.toUpperCase(),
                        style: const TextStyle(color: HsColors.cyan, fontSize: 11, letterSpacing: 2)),
                  ),
                ListTile(
                  dense: true,
                  title: Text(e.name),
                  subtitle: Text(e.equipment),
                  onTap: () => Navigator.pop(context, e),
                ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}
