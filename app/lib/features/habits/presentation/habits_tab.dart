import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../../core/widgets/system_panel.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/today.dart';
import '../../game/presentation/reward_presenter.dart';

const _suggestions = ['Doomscrolling', 'Smoking', 'Vaping', 'Junk food', 'Late nights', 'Gaming binges', 'Bad language'];

/// Quit streaks: days clean from a bad habit. Self-reported in the prototype.
class HabitsTab extends ConsumerWidget {
  const HabitsTab({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('What are you quitting?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, autofocus: true, maxLength: 60, decoration: const InputDecoration(hintText: 'e.g. Doomscrolling')),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in _suggestions) ActionChip(label: Text(s), onPressed: () => Navigator.pop(context, s)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('START')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      await ref.read(gameRepositoryProvider).addHabit(name);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You can track up to 5 habits.')));
      }
    }
    refreshGame(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    return today.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: TextButton(onPressed: () => refreshGame(ref), child: const Text('Could not load. Tap to retry.')),
      ),
      data: (t) => ListView(padding: const EdgeInsets.all(20), children: [
        const SystemPanel(
          title: 'QUIT STREAKS',
          child: Text(
            'Every clean day makes you stronger. Check in once a day for Discipline XP. '
            'If you slip, be honest. Your best streak is never lost.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.5),
          ),
        ),
        const SizedBox(height: 20),
        for (final h in t.habits) _HabitCard(habit: h),
        if (t.habits.length < 5)
          OutlinedButton.icon(
            onPressed: () => _add(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Quit a habit'),
          ),
      ]),
    );
  }
}

class _HabitCard extends ConsumerStatefulWidget {
  const _HabitCard({required this.habit});
  final QuitHabit habit;

  @override
  ConsumerState<_HabitCard> createState() => _HabitCardState();
}

class _HabitCardState extends ConsumerState<_HabitCard> {
  bool _busy = false;

  Future<void> _claim() async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(gameRepositoryProvider).claimHabit(widget.habit.id);
      if (mounted) await presentReward(context, ref, r, questTitle: r.questTitle ?? widget.habit.name);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Try again.')));
    }
    refreshGame(ref);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _slipped() async {
    final repo = ref.read(gameRepositoryProvider);
    await repo.resetHabit(widget.habit.id);
    refreshGame(ref);
    if (!mounted) return;
    await showSystemDialog(
      context,
      title: 'IT\'S OKAY',
      accent: HsColors.gold,
      button: 'START AGAIN',
      body: Text(
        'Thank you for being honest. Har master kabhi beginner tha.\n\n'
        'Your counter restarts today. Your best (${widget.habit.bestDays > widget.habit.days ? widget.habit.bestDays : widget.habit.days} days) stays on record.',
        textAlign: TextAlign.center,
        style: const TextStyle(height: 1.5),
      ),
    );
  }

  Future<void> _remove() async {
    await ref.read(gameRepositoryProvider).archiveHabit(widget.habit.id);
    refreshGame(ref);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: HsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HsColors.violet.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(h.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          PopupMenuButton<String>(
            color: HsColors.surfaceHigh,
            onSelected: (v) => v == 'slip' ? _slipped() : _remove(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'slip', child: Text('I slipped')),
              PopupMenuItem(value: 'remove', child: Text('Stop tracking')),
            ],
          ),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${h.days}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: HsColors.violet)),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(h.days == 1 ? 'day clean' : 'days clean', style: const TextStyle(color: HsColors.textDim)),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('best ${h.bestDays > h.days ? h.bestDays : h.days}',
                style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: HsColors.violet, minimumSize: const Size.fromHeight(44)),
            onPressed: h.claimedToday || _busy ? null : _claim,
            child: Text(h.claimedToday ? 'CHECKED IN TODAY' : 'STILL CLEAN TODAY  +20 XP'),
          ),
        ),
      ]),
    );
  }
}
