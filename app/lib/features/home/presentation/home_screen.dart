import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/pwa/pwa.dart';
import '../../../core/widgets/rank_badge.dart';
import '../../../core/widgets/system_panel.dart';
import '../../../core/widgets/xp_bar.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../../game/presentation/reward_presenter.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(dashboardProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('HUNTER SYSTEM', style: TextStyle(letterSpacing: 4, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings')),
        ],
      ),
      body: SafeArea(
        child: dash.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(dashboardProvider),
              child: const Text('Could not reach the System. Tap to retry.'),
            ),
          ),
          data: (d) => RefreshIndicator(
            onRefresh: () => ref.refresh(dashboardProvider.future),
            child: HomeBody(dashboard: d),
          ),
        ),
      ),
    );
  }
}

/// Separate from [HomeScreen] so the dev preview can render it with fake data.
class HomeBody extends StatelessWidget {
  const HomeBody({super.key, required this.dashboard, this.onCompleteTutorial});
  final Dashboard dashboard;
  final Future<AwardResult> Function(String code)? onCompleteTutorial;

  @override
  Widget build(BuildContext context) {
    final d = dashboard;
    final remaining = d.tutorial.where((q) => !q.done).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _HunterCard(d: d),
        const SizedBox(height: 14),
        _TodayCard(d: d),
        if (d.mainGoal != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: HsColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: const Border(left: BorderSide(color: HsColors.gold, width: 3)),
            ),
            child: Text.rich(TextSpan(children: [
              const TextSpan(text: 'WHY YOU STARTED  ', style: TextStyle(color: HsColors.gold, fontSize: 11, letterSpacing: 1.5)),
              TextSpan(text: d.mainGoal),
            ])),
          ),
        ],
        const SizedBox(height: 22),
        _SectionTitle(remaining.isEmpty ? 'STARTER QUESTS — CLEARED' : 'STARTER QUESTS'),
        if (remaining.isEmpty)
          const SystemPanel(
            child: Text('All starter quests cleared. Shabash!\nDaily quests arrive in the next System update.',
                textAlign: TextAlign.center),
          )
        else
          for (final q in d.tutorial) _QuestTile(quest: q, onComplete: onCompleteTutorial),
        const SizedBox(height: 22),
        const _SectionTitle('STATS'),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.95,
          children: [for (final s in d.stats) _StatTile(stat: s)],
        ),
        if (!pwaIsStandalone()) ...[
          const SizedBox(height: 22),
          OutlinedButton.icon(
            onPressed: () => context.push('/install'),
            icon: const Icon(Icons.install_mobile),
            label: const Text('Install the app on your home screen'),
          ),
        ],
      ],
    );
  }
}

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
          RankBadge(rank: d.overallRank, size: 64),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.displayName ?? 'Hunter', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('@${d.username ?? ''}  ·  #${d.signupNumber}', style: const TextStyle(color: HsColors.textDim)),
              const SizedBox(height: 4),
              Text(d.className ?? '', style: const TextStyle(color: HsColors.violet, fontWeight: FontWeight.w700)),
            ]),
          ),
          Column(children: [
            const Text('LEVEL', style: TextStyle(color: HsColors.textDim, fontSize: 11, letterSpacing: 2)),
            CountUp(value: d.hunterLevel, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          ]),
        ]),
        const SizedBox(height: 14),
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

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.d});
  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    final full = d.todayXp >= d.dailyCap;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: HsColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 2),
        child: Text(text,
            style: const TextStyle(color: HsColors.cyan, letterSpacing: 3, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

class _QuestTile extends ConsumerStatefulWidget {
  const _QuestTile({required this.quest, this.onComplete});
  final TutorialQuest quest;
  final Future<AwardResult> Function(String code)? onComplete;

  @override
  ConsumerState<_QuestTile> createState() => _QuestTileState();
}

class _QuestTileState extends ConsumerState<_QuestTile> {
  bool _busy = false;

  Future<void> _complete() async {
    setState(() => _busy = true);
    try {
      final complete = widget.onComplete ?? ref.read(gameRepositoryProvider).completeTutorial;
      final r = await complete(widget.quest.code);
      if (!mounted) return;
      await presentReward(context, ref, r, questTitle: widget.quest.title);
      ref.invalidate(dashboardProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not complete the quest. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: q.done ? 0.45 : 1,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            color: HsColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: q.done ? HsColors.surfaceHigh : HsColors.cyan.withValues(alpha: 0.3)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(q.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(q.subtitle, style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                const SizedBox(height: 6),
                Text('+${q.xp} XP  ·  ${q.stat}',
                    style: const TextStyle(color: HsColors.cyan, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(width: 8),
            q.done
                ? const Icon(Icons.check_circle, color: HsColors.cyan)
                : FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(76, 40)),
                    onPressed: _busy ? null : _complete,
                    child: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('DONE'),
                  ),
          ]),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});
  final StatInfo stat;

  @override
  Widget build(BuildContext context) {
    final c = rankColor(stat.rank);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: HsColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(stat.code, style: const TextStyle(fontWeight: FontWeight.w900)),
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
