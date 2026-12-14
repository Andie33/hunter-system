import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../game/data/game_repository.dart';
import '../../game/presentation/reward_presenter.dart';
import '../../rewards/data/rewards_repository.dart';
import '../data/tasks_repository.dart';
import '../../../core/widgets/motion.dart';

Future<String?> _ask(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: HsColors.surface,
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLength: 80, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        TextButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('ADD')),
      ],
    ),
  );
}

/// To-do list. Tasks you keep postponing turn into bosses.
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final t = await _ask(context, 'New task', 'e.g. Submit the assignment');
    if (t == null || t.isEmpty) return;
    try {
      await ref.read(tasksRepositoryProvider).add(t);
    } catch (_) {}
    ref.invalidate(tasksProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('TASKS & BOSSES')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('TASK'),
      ),
      body: tasks.when(
        loading: () => const HsLoader(),
        error: (_, _) => Center(child: TextButton(onPressed: () => ref.invalidate(tasksProvider), child: const Text('Retry'))),
        data: (list) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          Text(
            'Postpone a task 3 times (or leave it overdue) and it becomes a boss that grows stronger every day. '
            'Break it into small steps to hit it, then finish it for big loot.',
            style: TextStyle(color: HsColors.textDim, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (list.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 40),
              child: Text('No open tasks. Add the thing you have been avoiding.',
                  textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
            ),
          for (final t in list) t.isBoss ? BossCard(task: t) : _TaskTile(task: t),
        ]),
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task});
  final TaskItem task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    return Card(
      color: HsColors.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: IconButton(
          icon: const Icon(Icons.radio_button_unchecked),
          onPressed: () => finishTask(context, ref, t),
        ),
        title: Text(t.title),
        subtitle: Text(t.postpones == 0
            ? 'Due ${t.dueDay}'
            : 'Postponed ${t.postpones}x${t.postpones == 2 ? ' · one more and it becomes a boss!' : ''}',
            style: TextStyle(color: t.postpones >= 2 ? HsColors.danger : HsColors.textDim, fontSize: 12)),
        trailing: PopupMenuButton<String>(
          color: HsColors.surfaceHigh,
          onSelected: (v) async {
            final repo = ref.read(tasksRepositoryProvider);
            if (v == 'later') await repo.postpone(t.id);
            if (v == 'drop') await repo.drop(t.id);
            ref.invalidate(tasksProvider);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'later', child: Text('Postpone to tomorrow')),
            PopupMenuItem(value: 'drop', child: Text('Drop it (no longer needed)')),
          ],
        ),
      ),
    );
  }
}

Future<void> finishTask(BuildContext context, WidgetRef ref, TaskItem t) async {
  try {
    final (award, boss) = await ref.read(tasksRepositoryProvider).complete(t.id);
    ref.invalidate(tasksProvider);
    ref.invalidate(rewardsProvider);
    refreshGame(ref);
    if (!context.mounted) return;
    if (boss) {
      ref.read(feedbackProvider.notifier).play(Fx.rankup);
      await showSystemDialog(context,
          title: 'BOSS DEFEATED',
          accent: HsColors.danger,
          button: 'CLAIM LOOT',
          body: Text('"${t.title}" is finally done.\n\nAb kabhi "kal" nahi. +Epic chest',
              textAlign: TextAlign.center, style: const TextStyle(height: 1.5)));
    }
    if (award != null && context.mounted) await presentReward(context, ref, award, questTitle: award.questTitle ?? t.title);
  } catch (_) {}
}

class BossCard extends ConsumerWidget {
  const BossCard({super.key, required this.task, this.compact = false});
  final TaskItem task;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final frac = t.maxHp == 0 ? 0.0 : t.hp / t.maxHp;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(HsColors.danger.withValues(alpha: 0.08), HsColors.surface),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HsColors.danger.withValues(alpha: 0.8)),
        boxShadow: [BoxShadow(color: HsColors.danger.withValues(alpha: 0.25), blurRadius: 16)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.whatshot, color: HsColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('PROCRASTINATION BOSS', style: TextStyle(color: HsColors.danger, fontSize: 10, letterSpacing: 2)),
              Text(t.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: frac, minHeight: 10, backgroundColor: HsColors.surfaceHigh, color: HsColors.danger),
        ),
        const SizedBox(height: 4),
        Text('HP ${t.hp} / ${t.maxHp}${t.bossDays > 0 ? ' · grew for ${t.bossDays} day${t.bossDays == 1 ? '' : 's'}' : ''}',
            style: TextStyle(color: HsColors.textDim, fontSize: 12)),
        if (!compact) ...[
          const SizedBox(height: 8),
          for (final s in t.subtasks)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: s.done,
              title: Text(s.title, style: TextStyle(decoration: s.done ? TextDecoration.lineThrough : null)),
              onChanged: s.done
                  ? null
                  : (_) async {
                      final r = await ref.read(tasksRepositoryProvider).completeStep(s.id);
                      ref.invalidate(tasksProvider);
                      refreshGame(ref);
                      ref.read(feedbackProvider.notifier).play(r.crit ? Fx.crit : Fx.quest);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('${r.crit ? 'CRITICAL HIT! ' : ''}-${r.damage} HP'
                                '${r.award != null ? '  ·  +${r.award!.awarded} DIS' : ''}')));
                      }
                    },
            ),
          Row(children: [
            TextButton.icon(
              onPressed: () async {
                final s = await _ask(context, 'Add a small step', 'e.g. Open the document');
                if (s == null || s.isEmpty) return;
                try {
                  await ref.read(tasksRepositoryProvider).addStep(t.id, s);
                } catch (_) {}
                ref.invalidate(tasksProvider);
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Step'),
            ),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: HsColors.danger, minimumSize: const Size(0, 44)),
              onPressed: () => finishTask(context, ref, t),
              child: const Text('FINAL BLOW: DONE'),
            ),
          ]),
        ],
      ]),
    );
  }
}
