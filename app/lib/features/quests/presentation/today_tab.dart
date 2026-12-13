import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/env.dart';
import '../../dungeons/data/dungeons_repository.dart';
import '../../dungeons/presentation/dungeons_screen.dart';
import '../../journal/presentation/journal_screen.dart';
import '../../rewards/data/rewards_repository.dart';
import '../../rewards/presentation/rewards_screens.dart';
import '../../tasks/data/tasks_repository.dart';
import '../../tasks/presentation/tasks_screen.dart';
import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/pwa/pwa.dart';
import '../../../core/widgets/rank_badge.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../../core/widgets/system_panel.dart';
import '../../../core/widgets/xp_bar.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../../game/domain/today.dart';
import '../../game/presentation/reward_presenter.dart';
import '../../home/presentation/home_screen.dart';

class TodayTab extends ConsumerWidget {
  const TodayTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Show the System's news (yesterday's result, penalties, rank drops) once per load.
    ref.listen<AsyncValue<Today>>(todayProvider, (prev, next) {
      final t = next.value;
      if (t != null && (prev?.value == null || prev!.value!.day != t.day || prev.isLoading)) {
        _showNews(context, ref, t);
      }
    });

    final dash = ref.watch(dashboardProvider);
    final today = ref.watch(todayProvider);
    if (dash.hasError || today.hasError) {
      return Center(
        child: TextButton(
          onPressed: () => refreshGame(ref),
          child: Text('Could not reach the System. Tap to retry.${Env.dev ? '\n${dash.error ?? today.error}' : ''}'),
        ),
      );
    }
    final d = dash.value;
    final t = today.value;
    if (d == null || t == null) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: () async {
        refreshGame(ref);
        await ref.read(todayProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _HunterCard(d: d),
          const SizedBox(height: 12),
          _DayCard(d: d, t: t),
          if (t.missedInRow > 0) ...[const SizedBox(height: 12), _RankOnTheLine(missed: t.missedInRow)],
          if (t.mode != 'normal') ...[const SizedBox(height: 12), _ModeBanner(t: t)],
          if (d.mainGoal != null) ...[const SizedBox(height: 12), _GoalReminder(goal: d.mainGoal!)],
          if (t.wakeWindowOpen && !t.wakeChecked) ...[const SizedBox(height: 12), const _WakeCard()],
          const SizedBox(height: 20),
          _SectionTitle(
            'DAILY QUESTS',
            trailing: t.quests.isEmpty ? null : '${t.doneCount}/${t.quota} TO CLEAR',
            trailingColor: t.cleared ? HsColors.cyan : HsColors.textDim,
          ),
          if (t.quests.isEmpty)
            const SystemPanel(child: Text('No quests today. Aaram karein, Hunter.', textAlign: TextAlign.center))
          else ...[
            if (t.cleared) const _DayClearedPanel(),
            for (final q in t.quests) DailyQuestTile(quest: q, today: t),
          ],
          const _ExtrasSection(),
          if (d.tutorial.any((q) => !q.done)) ...[
            const SizedBox(height: 20),
            const _SectionTitle('STARTER QUESTS'),
            for (final q in d.tutorial.where((q) => !q.done)) _TutorialTile(quest: q),
          ],
          const SizedBox(height: 20),
          const _SectionTitle('STATS'),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [for (final s in d.stats) _StatTile(stat: s, focus: t.focusStats.contains(s.code))],
          ),
          if (t.balanceUnlocked)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('Hidden stat unlocked: BALANCE. Clear days across 3+ stats to grow it.',
                  style: TextStyle(color: HsColors.gold, fontSize: 12)),
            ),
          if (!pwaIsStandalone()) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => context.push('/install'),
              icon: const Icon(Icons.install_mobile),
              label: const Text('Install the app on your home screen'),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showNews(BuildContext context, WidgetRef ref, Today t) async {
  if (t.news.isEmpty && t.rankDrops == 0) return;
  final last = t.news.isEmpty ? null : t.news.last;
  final comeback = t.quests.any((q) => q.kind == 'comeback');
  final penalty = t.quests.any((q) => q.kind == 'penalty');
  final lines = <(String, Color)>[];
  if (comeback) {
    lines.add(('Welcome back, Hunter. No shame here. Start small: one comeback quest is waiting.', HsColors.cyan));
  } else if (last != null) {
    switch (last.result) {
      case 'cleared':
        lines.add(('Yesterday: DAY CLEARED. Streak ${t.streak} days. Shabash!', HsColors.cyan));
      case 'shielded':
        lines.add(('Yesterday was missed, but a shield protected your streak.', HsColors.gold));
      case 'rest':
        lines.add(('Rest day complete. Back to work, Hunter.', HsColors.text));
      case 'busy':
        lines.add(('Busy mode: your streak is frozen and safe.', HsColors.text));
      default:
        lines.add(('Yesterday: ${last.done}/${last.quota} quests. Your streak was reset.', HsColors.danger));
    }
  }
  if (penalty && !comeback) {
    lines.add(('A PENALTY quest has been issued. Complete it to restore your honour.', HsColors.danger));
  }
  if (t.rankDrops > 0) {
    lines.add(('3 empty days in a row: you will drop a tier on the ladders.', HsColors.danger));
  }
  if (lines.isEmpty || !context.mounted) return;
  ref.read(feedbackProvider.notifier).play(Fx.open);
  await showSystemDialog(
    context,
    title: 'DAILY REPORT',
    accent: penalty || t.rankDrops > 0 ? HsColors.danger : HsColors.cyan,
    body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (text, color) in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(text, style: TextStyle(color: color, height: 1.4)),
        ),
    ]),
  );
}

// ---------------------------------------------------------------- cards

class _HunterCard extends StatelessWidget {
  const _HunterCard({required this.d});
  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: HsColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: rankColor(d.overallRank).withValues(alpha: 0.35)),
      ),
      child: Column(children: [
        Row(children: [
          RankBadge(rank: d.overallRank, size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.displayName ?? 'Hunter', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('@${d.username ?? ''}  ·  #${d.signupNumber}', style: const TextStyle(color: HsColors.textDim)),
              const SizedBox(height: 2),
              Text(d.className ?? '', style: const TextStyle(color: HsColors.violet, fontWeight: FontWeight.w700)),
            ]),
          ),
          Column(children: [
            const Text('LEVEL', style: TextStyle(color: HsColors.textDim, fontSize: 11, letterSpacing: 2)),
            CountUp(value: d.hunterLevel, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          ]),
        ]),
        const SizedBox(height: 12),
        XpBar(value: d.levelProgress, color: HsColors.gold),
        const SizedBox(height: 6),
        Row(children: [
          Text('${d.levelXp} / ${d.levelXpNeeded} XP to level ${d.hunterLevel + 1}',
              style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
          const Spacer(),
          Text('${d.totalXp} total', style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
        ]),
      ]),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.d, required this.t});
  final Dashboard d;
  final Today t;

  @override
  Widget build(BuildContext context) {
    final full = d.todayXp >= d.dailyCap;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: HsColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.local_fire_department, color: HsColors.gold, size: 20),
          const SizedBox(width: 4),
          Text('${t.streak}-day streak',
              style: const TextStyle(fontWeight: FontWeight.w800, color: HsColors.gold)),
          const SizedBox(width: 6),
          Text('best ${t.best}', style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
          const Spacer(),
          for (var i = 0; i < 3; i++)
            Icon(i < t.shields ? Icons.shield : Icons.shield_outlined,
                size: 18, color: i < t.shields ? HsColors.cyan : HsColors.surfaceHigh),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Text('TODAY', style: TextStyle(color: HsColors.textDim, fontSize: 12, letterSpacing: 2)),
          const Spacer(),
          if (d.combo > 1)
            Text('COMBO x${d.combo}  ',
                style: const TextStyle(color: HsColors.violet, fontSize: 12, fontWeight: FontWeight.w800)),
          Text('${d.todayXp} / ${d.dailyCap} XP',
              style: TextStyle(color: full ? HsColors.danger : HsColors.text, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        XpBar(value: d.dailyCap == 0 ? 0 : d.todayXp / d.dailyCap, height: 6),
        if (full)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Daily XP limit reached. Rest bhi zaroori hai!',
                style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          ),
      ]),
    );
  }
}

class _RankOnTheLine extends StatelessWidget {
  const _RankOnTheLine({required this.missed});
  final int missed;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: HsColors.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: HsColors.danger.withValues(alpha: 0.6)),
        ),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: HsColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'RANK ON THE LINE: $missed/3 empty days in a row. '
              'Do at least one quest today or you get closer to dropping a tier.',
              style: const TextStyle(color: HsColors.danger, fontSize: 13, height: 1.4),
            ),
          ),
        ]),
      );
}

class _ModeBanner extends StatelessWidget {
  const _ModeBanner({required this.t});
  final Today t;

  @override
  Widget build(BuildContext context) => SystemPanel(
        title: t.mode == 'rest' ? 'REST DAY' : 'BUSY MODE',
        accent: HsColors.violet,
        child: Text(
          t.mode == 'rest'
              ? 'Aaram karein. No quests today and your streak is safe.'
              : 'Busy mode${t.busyUntil == null ? '' : ' until ${t.busyUntil}'}: one quest clears the day. '
                  'Your streak is frozen and safe.',
          textAlign: TextAlign.center,
        ),
      );
}

class _GoalReminder extends StatelessWidget {
  const _GoalReminder({required this.goal});
  final String goal;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HsColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: const Border(left: BorderSide(color: HsColors.gold, width: 3)),
        ),
        child: Text.rich(TextSpan(children: [
          const TextSpan(
              text: 'WHY YOU STARTED  ', style: TextStyle(color: HsColors.gold, fontSize: 11, letterSpacing: 1.5)),
          TextSpan(text: goal),
        ])),
      );
}

class _WakeCard extends ConsumerWidget {
  const _WakeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SystemPanel(
        title: 'WAKE-UP CHECK-IN',
        accent: HsColors.gold,
        child: Column(children: [
          const Text('Good morning, Hunter. Check in now to claim your Discipline XP.', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => checkInWake(context, ref), child: const Text("I'M UP")),
        ]),
      );
}

Future<void> checkInWake(BuildContext context, WidgetRef ref) async {
  try {
    final awards = await ref.read(gameRepositoryProvider).checkInWake();
    if (context.mounted) await presentRewards(context, ref, awards);
  } catch (_) {
    if (context.mounted) _snack(context, 'Check-in failed. It only works inside your wake-up window.');
  }
  refreshGame(ref);
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing, this.trailingColor});
  final String text;
  final String? trailing;
  final Color? trailingColor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 2),
        child: Row(children: [
          Text(text,
              style: const TextStyle(
                  color: HsColors.cyan, letterSpacing: 3, fontSize: 12, fontWeight: FontWeight.w700)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!,
                style: TextStyle(
                    color: trailingColor ?? HsColors.textDim, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );
}

// ---------------------------------------------------------------- quest tiles

class DailyQuestTile extends ConsumerStatefulWidget {
  const DailyQuestTile({super.key, required this.quest, required this.today});
  final DailyQuest quest;
  final Today today;

  @override
  ConsumerState<DailyQuestTile> createState() => _DailyQuestTileState();
}

class _DailyQuestTileState extends ConsumerState<DailyQuestTile> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeSelf() => _run(() async {
        try {
          final r = await ref.read(gameRepositoryProvider).completeQuest(widget.quest.id);
          if (mounted) await presentReward(context, ref, r, questTitle: widget.quest.title);
        } catch (_) {
          if (mounted) _snack(context, 'Could not complete the quest. Try again.');
        }
        refreshGame(ref);
      });

  @override
  Widget build(BuildContext context) {
    final q = widget.quest;
    final (badge, badgeColor) = switch (q.kind) {
      'starter' => ('2-MIN STARTER', HsColors.cyan),
      'penalty' => ('PENALTY', HsColors.danger),
      'comeback' => ('COMEBACK', HsColors.gold),
      'side' => ('SIDE QUEST', HsColors.textDim),
      _ => (null, HsColors.cyan),
    };
    final border = q.done
        ? HsColors.surfaceHigh
        : (q.kind == 'penalty' ? HsColors.danger.withValues(alpha: 0.6) : HsColors.cyan.withValues(alpha: 0.3));

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: q.done ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            color: HsColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (badge != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(badge,
                        style: TextStyle(color: badgeColor, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                  ),
                Text(q.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (q.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(q.subtitle, style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  Text('+${q.xp} XP  ·  ${q.stat}',
                      style: const TextStyle(color: HsColors.cyan, fontSize: 12, fontWeight: FontWeight.w700)),
                  if (!q.done && (q.verification == 'focus' || q.verification == 'reading')) ...[
                    const SizedBox(width: 10),
                    Text(
                      q.verification == 'focus' ? '${q.progress}/${q.target} min' : '${q.progress}/${q.target} pages',
                      style: const TextStyle(color: HsColors.textDim, fontSize: 12),
                    ),
                  ],
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            if (q.done)
              const Icon(Icons.check_circle, color: HsColors.cyan)
            else
              _action(q),
          ]),
        ),
      ),
    );
  }

  Widget _action(DailyQuest q) {
    Widget button(String label, VoidCallback? onPressed) => FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
          onPressed: _busy ? null : onPressed,
          child: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(label, style: const TextStyle(fontSize: 12)),
        );
    switch (q.verification) {
      case 'focus':
        return button('FOCUS', () => ref.read(homeTabProvider.notifier).show(2));
      case 'workout':
        return button('GYM', () => ref.read(homeTabProvider.notifier).show(1));
      case 'journal':
        return button('WRITE', () => newJournalEntry(context, ref, kind: q.title.startsWith('Guided')
                ? 'guided'
                : q.title.startsWith('Decision')
                    ? 'decision'
                    : 'free'));
      case 'reading':
        return button('LOG', () => showReadingSheet(context, ref));
      case 'wakeup':
        if (widget.today.wakeWindowOpen) return button("I'M UP", () => _run(() => checkInWake(context, ref)));
        return SizedBox(
          width: 86,
          child: Text('Window\n${widget.today.wakeWindow}',
              textAlign: TextAlign.center, style: const TextStyle(color: HsColors.textDim, fontSize: 11)),
        );
      default:
        return button('DONE', _completeSelf);
    }
  }
}

Future<void> showReadingSheet(BuildContext context, WidgetRef ref) async {
  final pages = TextEditingController();
  final book = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HsColors.surface,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('LOG READING', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        TextField(
          controller: pages,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Pages read'),
        ),
        const SizedBox(height: 10),
        TextField(controller: book, decoration: const InputDecoration(labelText: 'Book (optional)')),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('SAVE')),
        const SizedBox(height: 6),
        const Text('3 XP per page, up to 60 pages a day.',
            textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 12)),
      ]),
    ),
  );
  final n = int.tryParse(pages.text.trim());
  if (ok != true || n == null) return;
  if (n < 1 || n > 300) {
    if (context.mounted) _snack(context, 'Enter between 1 and 300 pages.');
    return;
  }
  try {
    final awards = await ref.read(gameRepositoryProvider).logReading(n, book.text.trim());
    if (context.mounted) await presentRewards(context, ref, awards);
  } catch (_) {
    if (context.mounted) _snack(context, 'Could not save. Try again.');
  }
  refreshGame(ref);
}

class _TutorialTile extends ConsumerStatefulWidget {
  const _TutorialTile({required this.quest});
  final TutorialQuest quest;

  @override
  ConsumerState<_TutorialTile> createState() => _TutorialTileState();
}

class _TutorialTileState extends ConsumerState<_TutorialTile> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.quest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: HsColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: HsColors.violet.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(q.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(q.subtitle, style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
              const SizedBox(height: 6),
              Text('+${q.xp} XP  ·  ${q.stat}',
                  style: const TextStyle(color: HsColors.violet, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40), backgroundColor: HsColors.violet),
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      final r = await ref.read(gameRepositoryProvider).completeTutorial(q.code);
                      if (context.mounted) await presentReward(context, ref, r, questTitle: q.title);
                    } catch (_) {
                      if (context.mounted) _snack(context, 'Could not complete the quest. Try again.');
                    }
                    refreshGame(ref);
                    if (mounted) setState(() => _busy = false);
                  },
            child: const Text('DONE', style: TextStyle(fontSize: 12)),
          ),
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat, required this.focus});
  final StatInfo stat;
  final bool focus;

  @override
  Widget build(BuildContext context) {
    final c = rankColor(stat.rank);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: HsColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: focus ? HsColors.cyan.withValues(alpha: 0.6) : c.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(stat.code, style: const TextStyle(fontWeight: FontWeight.w900)),
          if (focus) const Icon(Icons.my_location, size: 12, color: HsColors.cyan),
          const Spacer(),
          RankBadge(rank: stat.rank, size: 24),
        ]),
        const Spacer(),
        Text(stat.name, style: const TextStyle(color: HsColors.textDim, fontSize: 11), overflow: TextOverflow.ellipsis),
        Text('Lv ${stat.level}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        XpBar(value: stat.progress, color: c, height: 4),
      ]),
    );
  }
}

class _DayClearedPanel extends ConsumerWidget {
  const _DayClearedPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chest = ref.watch(rewardsProvider).value?.chests.where((c) => c.source == 'day').firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SystemPanel(
        title: 'DAY CLEARED',
        child: Column(children: [
          const Text('Streak secured. Shabash! Extra quests still give XP.', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Row(children: [
            if (chest != null) ...[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => openChest(context, ref, chest),
                  icon: const Icon(Icons.inventory_2, size: 18),
                  label: const Text('OPEN CHEST'),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.push('/recap'),
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('DAY RECAP'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Bosses and active dungeon floors, so they sit next to today's quests.
class _ExtrasSection extends ConsumerWidget {
  const _ExtrasSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bosses = ref.watch(tasksProvider).value?.where((t) => t.isBoss).toList() ?? const [];
    final openTasks = ref.watch(tasksProvider).value?.where((t) => !t.isBoss).length ?? 0;
    final runs = ref.watch(dungeonsProvider).value?.list.where((d) => d.active).toList() ?? const [];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (bosses.isNotEmpty) ...[
        const SizedBox(height: 20),
        const _SectionTitle('BOSSES', trailingColor: HsColors.danger),
        for (final b in bosses)
          GestureDetector(onTap: () => context.push('/tasks'), child: BossCard(task: b, compact: true)),
      ],
      if (runs.isNotEmpty) ...[
        const SizedBox(height: 20),
        const _SectionTitle('DUNGEON FLOORS'),
        for (final d in runs)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: HsColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HsColors.gold.withValues(alpha: 0.5)),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d.name} · floor ${d.floor + 1}/${d.floors}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(d.bossNext ? d.bossTask : d.dailyTask, style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                ]),
              ),
              const SizedBox(width: 8),
              d.clearedToday
                  ? const Icon(Icons.check_circle, color: HsColors.gold)
                  : FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: () => clearFloor(context, ref, d), child: const Text('DONE', style: TextStyle(fontSize: 12))),
            ]),
          ),
      ],
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => context.push('/tasks'),
            icon: const Icon(Icons.checklist, size: 18),
            label: Text(openTasks > 0 ? 'Tasks ($openTasks)' : 'Tasks'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => context.push('/dungeons'),
            icon: const Icon(Icons.castle_outlined, size: 18),
            label: const Text('Dungeons'),
          ),
        ),
      ]),
    ]);
  }
}
