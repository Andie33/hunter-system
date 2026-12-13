import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/rank_badge.dart';
import '../../../core/widgets/system_panel.dart';
import '../data/gym_repository.dart';
import '../domain/gym.dart';
import 'body_map.dart';
import 'workout_screen.dart';

class GymTab extends ConsumerWidget {
  const GymTab({super.key});

  Future<void> _weight(BuildContext context, WidgetRef ref, double? current) async {
    final c = TextEditingController(text: current?.toStringAsFixed(1) ?? '');
    final v = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Body weight (kg)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          const SizedBox(height: 8),
          const Text('Private. Used only to compare your lifts with strength standards.',
              style: TextStyle(color: HsColors.textDim, fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text.trim())), child: const Text('SAVE')),
        ],
      ),
    );
    if (v == null || v < 25 || v > 300) return;
    await ref.read(gymRepositoryProvider).setBodyWeight(v);
    ref.invalidate(gymProvider);
  }

  Future<void> _pickProgram(BuildContext context, WidgetRef ref, Gym g) async {
    final programs = await ref.read(programsProvider.future);
    if (!context.mounted) return;
    final code = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: HsColors.surface,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          const Text('CHOOSE A PROGRAM', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final p in programs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${p.description}\n${p.days.map((d) => d.name).join(' · ')}'),
              isThreeLine: true,
              trailing: p.code == g.programCode ? const Icon(Icons.check, color: HsColors.cyan) : null,
              onTap: () => Navigator.pop(context, p.code),
            ),
          if (g.programCode != null)
            TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('No program (free training)')),
        ]),
      ),
    );
    if (code == null) return;
    await ref.read(gymRepositoryProvider).chooseProgram(code.isEmpty ? null : code);
    ref.invalidate(gymProvider);
  }

  Future<void> _start(BuildContext context, WidgetRef ref, Gym g, {required bool program}) async {
    ProgramDay? day;
    if (program && g.programCode != null) {
      final programs = await ref.read(programsProvider.future);
      final p = programs.firstWhere((p) => p.code == g.programCode);
      day = p.days.firstWhere((d) => d.index == g.nextDayIndex, orElse: () => p.days.first);
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => WorkoutScreen(programCode: day == null ? null : g.programCode, day: day),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gym = ref.watch(gymProvider);
    return gym.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: TextButton(onPressed: () => ref.invalidate(gymProvider), child: const Text('Could not load. Tap to retry.')),
      ),
      data: (g) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(gymProvider),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          SystemPanel(
            title: 'STRENGTH',
            child: Column(children: [
              BodyMap(ranks: {for (final m in g.muscles) m.code: m.rank}),
              const SizedBox(height: 8),
              Text('${g.weekSets} sets this week', style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 16),
          // Program / start
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: HsColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HsColors.cyan.withValues(alpha: 0.3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('PROGRAM', style: TextStyle(color: HsColors.textDim, fontSize: 11, letterSpacing: 2)),
                    Text(g.programName ?? 'Free training', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (g.nextDayName != null)
                      Text('Next: ${g.nextDayName}', style: const TextStyle(color: HsColors.cyan, fontSize: 13)),
                  ]),
                ),
                TextButton(onPressed: () => _pickProgram(context, ref, g), child: const Text('CHANGE')),
              ]),
              const SizedBox(height: 12),
              if (g.programCode != null)
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => _start(context, ref, g, program: true),
                  child: Text('START ${g.nextDayName?.toUpperCase() ?? 'WORKOUT'}'),
                ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: () => _start(context, ref, g, program: false),
                child: const Text('Log a free workout'),
              ),
              if (g.workoutsToday > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    g.workoutsToday >= 2 ? 'Trained twice today. More sessions log, but earn no XP.' : 'Trained today. Shabash!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: HsColors.textDim, fontSize: 12),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 20),
          const Text('MUSCLE RANKS', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final m in g.muscles) _MuscleRow(m: m),
          const SizedBox(height: 4),
          const Text(
            'Ranks compare your best lift (vs body weight) with strength standards. B = intermediate. '
            'A muscle untrained for 2+ weeks slowly loses rank.',
            style: TextStyle(color: HsColors.textDim, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.monitor_weight_outlined),
            title: const Text('Body weight'),
            subtitle: Text(g.bodyWeight == null ? 'Not set (70 kg assumed)' : '${g.bodyWeight!.toStringAsFixed(1)} kg · private'),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: () => _weight(context, ref, g.bodyWeight),
          ),
          if (g.recent.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('RECENT', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
            for (final w in g.recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(w.title),
                subtitle: Text('${w.day} · ${w.sets} sets · ${w.minutes} min'
                    '${w.volume > 0 ? ' · ${w.volume.round()} kg volume' : ''}'),
              ),
          ],
        ]),
      ),
    );
  }
}

class _MuscleRow extends StatelessWidget {
  const _MuscleRow({required this.m});
  final MuscleRank m;

  @override
  Widget build(BuildContext context) {
    final idle = m.lastTrained == null ? null : DateTime.now().difference(DateTime.parse(m.lastTrained!)).inDays;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        RankBadge(rank: m.rank, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (m.score / 1.3).clamp(0, 1).toDouble(),
                minHeight: 5,
                backgroundColor: HsColors.surfaceHigh,
                color: rankColor(m.rank),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 74,
          child: Text(
            idle == null ? 'not trained' : (idle > 14 ? 'rusty · ${idle}d' : '${m.sets28d} sets/4w'),
            textAlign: TextAlign.right,
            style: TextStyle(color: idle != null && idle > 14 ? HsColors.danger : HsColors.textDim, fontSize: 11),
          ),
        ),
      ]),
    );
  }
}
