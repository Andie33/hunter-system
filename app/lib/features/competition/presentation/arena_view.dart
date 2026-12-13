import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../social/presentation/social_widgets.dart';
import '../data/competition_repository.dart';

/// League, ladders, area war and "how am I doing" comparisons. Every comparison ends with a next step.
class ArenaView extends ConsumerWidget {
  const ArenaView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
        onRefresh: () async => refreshCompetition(ref),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: const [
          _LeagueCard(),
          SizedBox(height: 12),
          _ComparisonCard(),
          SizedBox(height: 12),
          _LadderCard(),
          SizedBox(height: 12),
          _WarCard(),
        ]),
      );
}

const _tierColors = [Color(0xFFB07A45), Color(0xFFC9D3DD), HsColors.gold, Color(0xFF5FE3C0), Color(0xFF7FD8FF), HsColors.violet];

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.accent = HsColors.cyan, this.trailing});
  final String title;
  final Widget child;
  final Color accent;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HsColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(title, style: TextStyle(color: accent, letterSpacing: 2, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
            ?trailing,
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

Widget _loading(AsyncValue<Object?> v, Widget Function() data, VoidCallback retry) => v.when(
      loading: () => const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => TextButton(onPressed: retry, child: const Text('Could not load. Tap to retry.')),
      data: (_) => data(),
    );

class Arrow extends StatelessWidget {
  const Arrow(this.delta, {super.key});
  final int delta;

  @override
  Widget build(BuildContext context) {
    if (delta == 0) return const Icon(Icons.remove, size: 14, color: HsColors.textDim);
    final up = delta > 0;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? Icons.arrow_drop_up : Icons.arrow_drop_down, size: 20, color: up ? const Color(0xFF4ADE80) : HsColors.danger),
      Text('${delta.abs()}', style: TextStyle(fontSize: 11, color: up ? const Color(0xFF4ADE80) : HsColors.danger)),
    ]);
  }
}

class _Row extends StatelessWidget {
  const _Row(this.r, {this.showArrow = true});
  final LadderRow r;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final zoneColor = switch (r.zone) { 'up' => const Color(0xFF4ADE80), 'down' => HsColors.danger, _ => null };
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: r.me ? HsColors.cyan.withValues(alpha: 0.08) : null,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: zoneColor ?? Colors.transparent, width: 3)),
      ),
      child: Row(children: [
        SizedBox(width: 26, child: Text('${r.place}', style: const TextStyle(fontWeight: FontWeight.w800, color: HsColors.textDim))),
        PlayerAvatar(player: r.player, size: 30),
        const SizedBox(width: 8),
        Expanded(child: PlayerName(player: r.player, suffix: r.me ? ' (you)' : null)),
        if (showArrow) SizedBox(width: 34, child: Arrow(r.arrow)),
        SizedBox(
          width: 64,
          child: Text('${r.points}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, color: HsColors.cyan)),
        ),
      ]),
    );
  }
}

class _LeagueCard extends ConsumerWidget {
  const _LeagueCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(leagueProvider);
    final l = v.value;
    final color = l == null ? HsColors.cyan : _tierColors[(l.tier - 1).clamp(0, 5)];
    return _Card(
      title: l == null ? 'LEAGUE' : '${l.tierName.toUpperCase()} LEAGUE',
      accent: color,
      trailing: l == null
          ? null
          : Text('${l.season} · week ${l.seasonWeek}/${l.seasonWeeks}', style: const TextStyle(color: HsColors.textDim, fontSize: 11)),
      child: _loading(v, () {
        final me = l!.members.where((m) => m.me).firstOrNull;
        final days = l.weekEnds.difference(DateTime.now()).inDays + 1;
        final last = l.lastWeek;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (last != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                switch (last['result']) {
                  'up' => 'Last week: #${last['place']} of ${last['size']}. Promoted!',
                  'down' => 'Last week: #${last['place']} of ${last['size']}. Dropped a league. Bounce back.',
                  _ => 'Last week: #${last['place']} of ${last['size']}. Held your league.',
                },
                style: const TextStyle(color: HsColors.textDim, fontSize: 12),
              ),
            ),
          for (final m in l.members) _Row(m, showArrow: false),
          const SizedBox(height: 6),
          if (l.zoneSize == 0)
            const Text('Promotion opens when your league has 3+ hunters.', style: TextStyle(color: HsColors.textDim, fontSize: 12))
          else if (me?.zone == 'up')
            Text('Promotion zone. Hold it for $days more day${days == 1 ? '' : 's'}.',
                style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 12, fontWeight: FontWeight.w700))
          else if (me?.zone == 'down')
            const Text('Demotion zone. Clear today\'s quests to climb out.',
                style: TextStyle(color: HsColors.danger, fontSize: 12, fontWeight: FontWeight.w700))
          else
            Text('Top ${l.zoneSize} go up, bottom ${l.zoneSize} go down. $days day${days == 1 ? '' : 's'} left.',
                style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
        ]);
      }, () => ref.invalidate(leagueProvider)),
    );
  }
}

class _ComparisonCard extends ConsumerWidget {
  const _ComparisonCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(comparisonProvider);
    return _Card(
      title: 'YOU vs PAST YOU',
      accent: HsColors.violet,
      child: _loading(v, () {
        final c = v.value!;
        int n(String k) => (c[k] as num?)?.toInt() ?? 0;
        final week = n('week'), lastSame = n('last_week_same_point'), month = n('month'), prev = n('prev_month');
        final beaten = (c['peer_percent_beaten'] as num?)?.toInt();
        Widget line(IconData icon, String text, {Color color = HsColors.text}) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 18, color: HsColors.textDim),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: TextStyle(color: color))),
              ]),
            );
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          line(Icons.history,
              week >= lastSame
                  ? 'This week $week XP vs $lastSame at this point last week. You\'re ahead of past you.'
                  : 'This week $week XP vs $lastSame at this point last week. ${lastSame - week} XP to catch past you.'),
          line(Icons.calendar_month,
              prev == 0 ? 'Last 30 days: $month XP.' : 'Last 30 days: $month XP (${month >= prev ? '+' : ''}${prev == 0 ? 0 : ((month - prev) * 100 / prev).round()}% vs the 30 before).'),
          if (beaten != null)
            line(Icons.groups_2_outlined,
                'You out-earned $beaten% of hunters like you this week (${c['peer_label']}).${beaten < 50 ? ' One focus session moves you up.' : ''}'),
          line(Icons.local_fire_department,
              '${n('area_trained_today')} in ${c['area_name'] ?? 'your area'} trained today · ${n('city_focused_today')} focused · ${n('city_cleared_today')} cleared their day.',
              color: HsColors.textDim),
        ]);
      }, () => ref.invalidate(comparisonProvider)),
    );
  }
}

class _LadderCard extends ConsumerStatefulWidget {
  const _LadderCard();

  @override
  ConsumerState<_LadderCard> createState() => _LadderCardState();
}

class _LadderCardState extends ConsumerState<_LadderCard> {
  String _scope = 'area';
  String _period = 'week';

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(ladderProvider((_scope, _period)));
    return _Card(
      title: 'LADDERS',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (k, label) in const [('area', 'Area'), ('city', 'City')])
            ChoiceChip(label: Text(label), selected: _scope == k, onSelected: (_) => setState(() => _scope = k)),
          const SizedBox(width: 8),
          for (final (k, label) in const [('week', 'This week'), ('all', 'All time')])
            ChoiceChip(label: Text(label), selected: _period == k, onSelected: (_) => setState(() => _period = k)),
        ]),
        const SizedBox(height: 10),
        _loading(v, () {
          final l = v.value!;
          if (l.hidden) return Text(l.reason ?? '', style: const TextStyle(color: HsColors.textDim));
          final rows = l.rows;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (l.place != null)
              Row(children: [
                Expanded(
                  child: Text('#${l.place} of ${l.count} in ${l.scopeName}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                if (l.topPercent != null && l.topPercent! <= 50)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: HsColors.gold.withValues(alpha: 0.15)),
                    child: Text('TOP ${l.topPercent}%', style: const TextStyle(color: HsColors.gold, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                const SizedBox(width: 6),
                Arrow(l.arrow),
              ]),
            if (l.nextName != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Pass ${l.nextName}: ${l.nextGap} XP to go. A quest or two does it.',
                    style: const TextStyle(color: HsColors.cyan, fontSize: 12)),
              )
            else if (l.place == 1)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('You\'re #1. Everyone is chasing you now.', style: TextStyle(color: HsColors.gold, fontSize: 12)),
              ),
            if (l.passedMe.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Passed you today: ${l.passedMe.join(', ')}. Take your spot back.',
                    style: const TextStyle(color: HsColors.danger, fontSize: 12)),
              ),
            const SizedBox(height: 8),
            for (final (i, r) in rows.indexed) ...[
              if (i > 0 && r.place > rows[i - 1].place + 1)
                const Padding(padding: EdgeInsets.symmetric(vertical: 2), child: Center(child: Text('···', style: TextStyle(color: HsColors.textDim)))),
              _Row(r),
            ],
          ]);
        }, () => ref.invalidate(ladderProvider)),
      ]),
    );
  }
}

class _WarCard extends ConsumerWidget {
  const _WarCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(areaWarProvider);
    return _Card(
      title: 'AREA WAR',
      accent: HsColors.danger,
      trailing: v.value == null ? null : Text('${v.value!.daysLeft} days left', style: const TextStyle(color: HsColors.textDim, fontSize: 11)),
      child: _loading(v, () {
        final w = v.value;
        if (w == null) return const Text('Set your city in your profile to join.', style: TextStyle(color: HsColors.textDim));
        final top = w.standings.isEmpty ? 1.0 : max(1.0, (w.standings.first['points'] as num? ?? 1).toDouble());
        final mine = w.mine;
        final myAreaPts = (mine?['points'] as num?)?.toInt() ?? 0;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final s in w.standings)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                SizedBox(width: 22, child: Text('${s['place']}', style: const TextStyle(color: HsColors.textDim, fontWeight: FontWeight.w800))),
                SizedBox(
                  width: 52,
                  child: Text('${s['area']}',
                      style: TextStyle(fontWeight: FontWeight.w800, color: s['mine'] == true ? HsColors.cyan : HsColors.text)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: ((s['points'] as num).toDouble() / top).clamp(0.0, 1.0),
                      color: s['mine'] == true ? HsColors.cyan : HsColors.textDim,
                      backgroundColor: HsColors.surfaceHigh,
                    ),
                  ),
                ),
                SizedBox(width: 70, child: Text('${s['points']}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
              ]),
            ),
          const SizedBox(height: 4),
          if (mine != null)
            Text(
              'You gave ${w.myPoints} XP: ${myAreaPts == 0 ? 0 : (w.myPoints * 100 / myAreaPts).round()}% of ${w.myArea}\'s total. '
              '${mine['place'] == 1 ? 'Hold the lead.' : 'Every quest pushes ${w.myArea} up.'}',
              style: const TextStyle(color: HsColors.textDim, fontSize: 12),
            ),
          if (w.lastWinner != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Last month\'s champion: ${w.lastWinner}', style: const TextStyle(color: HsColors.gold, fontSize: 12)),
            ),
          if (w.myArea != null) ...[
            const SizedBox(height: 12),
            Text('${w.myArea} HALL OF FAME', style: const TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (w.captain != null) _role(Icons.shield_outlined, 'Captain', w.captain!.name, w.captain!.isBot),
            if (w.mvp != null) _role(Icons.star_outline, 'MVP last week', w.mvp!.name, w.mvp!.isBot),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in w.statKings)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('#1 ${k['stat']}: ${k['me'] == true ? 'You' : k['name']}${k['is_bot'] == true ? ' (bot)' : ''}',
                      style: TextStyle(fontSize: 11, color: k['me'] == true ? HsColors.gold : HsColors.text)),
                ),
            ]),
            const SizedBox(height: 4),
            const Text('Beat a #1 in their stat to take the spot.', style: TextStyle(color: HsColors.textDim, fontSize: 11)),
          ],
        ]);
      }, () => ref.invalidate(areaWarProvider)),
    );
  }

  Widget _role(IconData icon, String role, String name, bool bot) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(icon, size: 16, color: HsColors.gold),
          const SizedBox(width: 6),
          Text('$role: ', style: const TextStyle(color: HsColors.textDim)),
          Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (bot) const BotChip(),
        ]),
      );
}
