import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../home/presentation/home_screen.dart';
import '../data/social_repository.dart';
import '../../competition/presentation/arena_view.dart';
import 'party_view.dart';
import 'social_widgets.dart';

/// Social hub: Feed, Friends (board, rival, duels), Party (streak + vows), Arena (league, ladders, area war).
class SocialTab extends StatelessWidget {
  const SocialTab({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 4,
        child: Column(children: [
          TabBar(
            indicatorColor: HsColors.cyan,
            labelColor: HsColors.cyan,
            unselectedLabelColor: HsColors.textDim,
            tabs: [Tab(text: 'FEED'), Tab(text: 'FRIENDS'), Tab(text: 'PARTY'), Tab(text: 'ARENA')],
            labelPadding: EdgeInsets.zero,
          ),
          Expanded(child: TabBarView(children: [_FeedView(), _FriendsView(), PartyView(), ArenaView()])),
        ]),
      );
}

Future<void> runSocial(BuildContext context, WidgetRef ref, Future<void> Function() action, {String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
  }
  refreshSocial(ref);
}

// ------------------------------------------------------------------ feed
const _reactionIcons = {
  'fire': Icons.local_fire_department,
  'strong': Icons.fitness_center,
  'clap': Icons.celebration,
  'salute': Icons.military_tech,
};

(IconData, Color, String) describeEvent(FeedEvent e) {
  final p = e.payload;
  return switch (e.kind) {
    'overall_rank' => (Icons.keyboard_double_arrow_up, rankColor('${p['to']}'), 'ranked up to ${p['to']}-Rank'),
    'stat_rank' => (Icons.trending_up, rankColor('${p['to']}'), 'reached ${p['stat']} rank ${p['to']}'),
    'hunter_level' => (Icons.auto_awesome, HsColors.cyan, 'reached Hunter Level ${p['to']}'),
    'title' => (Icons.workspace_premium, HsColors.gold, 'earned the title "${p['name']}"'),
    'pr' => (Icons.fitness_center, HsColors.danger,
        'set a PR: ${p['exercise']} (${(p['e1rm'] as num?)?.toStringAsFixed(1) ?? '?'} kg est. 1RM)'),
    'boss' => (Icons.whatshot, HsColors.violet, 'defeated a procrastination boss (${p['hp']} HP)'),
    'dungeon' => (Icons.castle, HsColors.violet, 'cleared the dungeon ${p['name']}'),
    'streak' => (Icons.local_fire_department, Colors.orange, 'hit a ${p['days']}-day streak'),
    'vow_kept' => (Icons.verified, HsColors.gold, 'kept their vow for ${p['days']} days: ${p['text']}'),
    'vow_broken' => (Icons.heart_broken, HsColors.textDim, 'broke a vow: ${p['text']}'),
    'duel_won' => (Icons.sports_kabaddi, HsColors.cyan, 'won a ${p['days']}-day duel'),
    'league_up' => (Icons.emoji_events, HsColors.gold, 'was promoted to the ${p['tier']} league'),
    _ => (Icons.bolt, HsColors.cyan, e.kind),
  };
}

class _FeedView extends ConsumerWidget {
  const _FeedView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    return RefreshIndicator(
      onRefresh: () async => refreshSocial(ref),
      child: feed.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Retry(onTap: () => refreshSocial(ref)),
        data: (events) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No wins yet. Add friends to see theirs here.',
                  textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
            ),
          for (final e in events) _FeedCard(e),
          const SizedBox(height: 16),
          const Icon(Icons.check_circle_outline, color: HsColors.textDim),
          const SizedBox(height: 6),
          const Text("You're all caught up.", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('Your quests are waiting.', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
          const SizedBox(height: 10),
          Center(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => ref.read(homeTabProvider.notifier).show(0),
              child: const Text('GO TO TODAY'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FeedCard extends ConsumerWidget {
  const _FeedCard(this.e);
  final FeedEvent e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (icon, color, text) = describeEvent(e);
    return Card(
      color: HsColors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            PlayerAvatar(player: e.player, size: 36),
            const SizedBox(width: 10),
            Expanded(child: PlayerName(player: e.mine ? _you(e.player) : e.player)),
            Text(ago(e.at), style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            for (final r in _reactionIcons.entries)
              _ReactionButton(
                icon: r.value,
                count: e.reactions[r.key] ?? 0,
                selected: e.myReaction == r.key,
                onTap: e.mine
                    ? null
                    : () => runSocial(context, ref,
                        () => ref.read(socialRepositoryProvider).react(e.id, e.myReaction == r.key ? null : r.key)),
              ),
          ]),
        ]),
      ),
    );
  }

  PlayerCard _you(PlayerCard p) => PlayerCard(
      id: p.id, username: p.username, name: 'You', isBot: false, level: p.level, rank: p.rank, totalXp: p.totalXp,
      avatar: p.avatar, inactiveDays: 0);
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({required this.icon, required this.count, required this.selected, this.onTap});
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = selected ? HsColors.cyan : HsColors.textDim;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: c),
          if (count > 0) ...[const SizedBox(width: 3), Text('$count', style: TextStyle(color: c, fontSize: 12))],
        ]),
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      Center(child: TextButton(onPressed: onTap, child: const Text('Could not load. Tap to retry.')));
}

// ------------------------------------------------------------------ friends
class _FriendsView extends ConsumerWidget {
  const _FriendsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(friendsBoardProvider);
    final rival = ref.watch(rivalProvider).value;
    final duels = ref.watch(duelsProvider).value ?? const [];
    return RefreshIndicator(
      onRefresh: () async => refreshSocial(ref),
      child: board.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Retry(onTap: () => refreshSocial(ref)),
        data: (b) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          if (rival != null) _RivalCard(rival),
          for (final d in duels) _DuelCard(d),
          if (b.requests.isNotEmpty) ...[
            const _Header('FRIEND REQUESTS'),
            for (final p in b.requests)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: PlayerAvatar(player: p),
                title: PlayerName(player: p),
                subtitle: Text(playerLine(p), style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Decline',
                    icon: const Icon(Icons.close, color: HsColors.textDim),
                    onPressed: () => runSocial(context, ref, () => ref.read(socialRepositoryProvider).respond(p.id, false)),
                  ),
                  IconButton(
                    tooltip: 'Accept',
                    icon: const Icon(Icons.check, color: HsColors.cyan),
                    onPressed: () => runSocial(context, ref, () => ref.read(socialRepositoryProvider).respond(p.id, true),
                        done: 'You and ${p.name} are now friends.'),
                  ),
                ]),
              ),
          ],
          const _Header('THIS WEEK'),
          for (final (i, r) in b.rows.indexed) _BoardTile(rank: i + 1, row: r),
          if (b.rows.length <= 1)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Just you so far. Add a friend to start competing.', style: TextStyle(color: HsColors.textDim)),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.person_add_alt),
            label: const Text('FIND PLAYERS'),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: HsColors.surface,
              builder: (_) => const _SearchSheet(),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text, style: const TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

class _BoardTile extends StatelessWidget {
  const _BoardTile({required this.rank, required this.row});
  final int rank;
  final BoardRow row;

  @override
  Widget build(BuildContext context) {
    final p = row.player;
    return InkWell(
      onTap: row.me ? null : () => showPlayerSheet(context, p),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: row.me ? HsColors.cyan.withValues(alpha: 0.08) : HsColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: row.me ? HsColors.cyan.withValues(alpha: 0.5) : HsColors.surfaceHigh),
        ),
        child: Row(children: [
          SizedBox(width: 22, child: Text('$rank', style: const TextStyle(fontWeight: FontWeight.w800, color: HsColors.textDim))),
          // quest ring: today's quests done
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  value: row.total == 0 ? 0 : (row.done / row.total).clamp(0.0, 1.0),
                  strokeWidth: 3,
                  color: row.done >= row.total ? HsColors.gold : HsColors.cyan,
                  backgroundColor: HsColors.surfaceHigh,
                ),
              ),
              PlayerAvatar(player: p, size: 34),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PlayerName(player: p, suffix: row.me ? ' (you)' : null),
              Text('${playerLine(p)} · ${row.done}/${row.total} quests',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${row.weekXp}', style: const TextStyle(fontWeight: FontWeight.w800, color: HsColors.cyan)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.local_fire_department, size: 13, color: Colors.orange),
              Text('${row.streak}', style: const TextStyle(fontSize: 12, color: HsColors.textDim)),
            ]),
          ]),
        ]),
      ),
    );
  }
}

class _RivalCard extends StatelessWidget {
  const _RivalCard(this.r);
  final Rival r;

  @override
  Widget build(BuildContext context) {
    final ahead = r.myWeek >= r.theirWeek;
    final gap = (r.myWeek - r.theirWeek).abs();
    return Card(
      color: HsColors.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: HsColors.danger.withValues(alpha: 0.5))),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showPlayerSheet(context, r.player),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('RIVAL OF THE WEEK', style: TextStyle(color: HsColors.danger, letterSpacing: 2, fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              PlayerAvatar(player: r.player, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PlayerName(player: r.player),
                  Text(playerLine(r.player), style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Text('You ${r.myWeek}', style: const TextStyle(color: HsColors.cyan, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('${r.theirWeek} ${r.player.name}', style: const TextStyle(color: HsColors.danger, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            VersusBar(mine: r.myWeek, theirs: r.theirWeek),
            const SizedBox(height: 6),
            Text(
              gap == 0
                  ? 'Dead even. One quest decides it.'
                  : ahead
                      ? 'You lead by $gap XP. Keep the gap.'
                      : 'Only $gap XP behind. One focus session closes it.',
              style: const TextStyle(color: HsColors.textDim, fontSize: 12),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DuelCard extends ConsumerWidget {
  const _DuelCard(this.d);
  final Duel d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(socialRepositoryProvider);
    final left = d.endsAt?.difference(DateTime.now());
    final status = switch (d.status) {
      'pending' => d.incoming ? 'challenged you to a ${d.days}-day duel' : 'waiting for them to accept',
      'active' => left == null ? 'in progress' : 'ends in ${left.inHours >= 24 ? '${left.inDays}d' : '${left.inHours}h'}',
      'done' => d.draw ? 'Draw' : (d.won ? 'You won!' : 'You lost this one'),
      _ => d.status,
    };
    return Card(
      color: HsColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.sports_kabaddi, color: HsColors.cyan, size: 20),
            const SizedBox(width: 8),
            Text('DUEL vs ', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
            Flexible(child: PlayerName(player: d.opponent)),
            const Spacer(),
            Text(status, style: TextStyle(color: d.won ? HsColors.gold : HsColors.textDim, fontSize: 12)),
          ]),
          if (d.status != 'pending') ...[
            const SizedBox(height: 8),
            Row(children: [
              Text('You ${d.myXp}', style: const TextStyle(color: HsColors.cyan, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('${d.theirXp}', style: const TextStyle(color: HsColors.danger, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            VersusBar(mine: d.myXp, theirs: d.theirXp),
          ],
          if (d.status == 'pending' && d.incoming)
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => runSocial(context, ref, () => repo.respondDuel(d.id, false)), child: const Text('DECLINE')),
              TextButton(
                  onPressed: () => runSocial(context, ref, () => repo.respondDuel(d.id, true), done: 'Duel on. Most XP wins.'),
                  child: const Text('ACCEPT')),
            ]),
        ]),
      ),
    );
  }
}

/// Actions on another player: compare, duel, add to party, remove.
Future<void> showPlayerSheet(BuildContext context, PlayerCard p) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: HsColors.surface,
      builder: (_) => _PlayerSheet(p),
    );

class _PlayerSheet extends ConsumerWidget {
  const _PlayerSheet(this.p);
  final PlayerCard p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(socialRepositoryProvider);
    final nav = Navigator.of(context);
    Future<void> act(Future<void> Function() f, String done) async {
      nav.pop();
      await runSocial(context, ref, f, done: done);
    }

    return SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: PlayerAvatar(player: p, size: 48),
          title: PlayerName(player: p),
          subtitle: Text([playerLine(p), if (p.title != null) p.title!, if (p.area != null) p.area!].join(' · '),
              style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
        ),
        const Divider(color: HsColors.surfaceHigh),
        ListTile(
          leading: const Icon(Icons.compare_arrows),
          title: const Text('Compare stats'),
          onTap: () {
            nav.pop();
            context.push('/compare/${p.id}');
          },
        ),
        ListTile(
          leading: const Icon(Icons.sports_kabaddi),
          title: const Text('Duel: 3 days'),
          subtitle: const Text('Most XP wins a chest', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          onTap: () => act(() => repo.challenge(p.id, 3), p.isBot ? 'Duel started!' : 'Challenge sent.'),
        ),
        ListTile(
          leading: const Icon(Icons.sports_kabaddi),
          title: const Text('Duel: 7 days'),
          onTap: () => act(() => repo.challenge(p.id, 7), p.isBot ? 'Duel started!' : 'Challenge sent.'),
        ),
        ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: const Text('Add to my party'),
          onTap: () => act(() => repo.addMember(p.id), '${p.name} joined your party.'),
        ),
        ListTile(
          leading: const Icon(Icons.person_remove_outlined, color: HsColors.textDim),
          title: const Text('Remove friend', style: TextStyle(color: HsColors.textDim)),
          onTap: () => act(() => repo.removeFriend(p.id), 'Removed.'),
        ),
      ]),
    );
  }
}

class _SearchSheet extends ConsumerStatefulWidget {
  const _SearchSheet();

  @override
  ConsumerState<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends ConsumerState<_SearchSheet> {
  List<PlayerCard>? _results;
  final _sent = <String, String>{};

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    try {
      final r = await ref.read(socialRepositoryProvider).search(q);
      if (mounted) setState(() => _results = r);
    } catch (_) {
      if (mounted) setState(() => _results = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by username'),
              onChanged: _search,
            ),
          ),
          Expanded(
            child: _results == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(children: [
                    if (_results!.isEmpty)
                      const Padding(padding: EdgeInsets.all(16), child: Text('No players found.', style: TextStyle(color: HsColors.textDim))),
                    for (final p in _results!) _row(p),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _row(PlayerCard p) {
    final status = _sent[p.id] ?? p.extra['friend_status'] as String?;
    return ListTile(
      leading: PlayerAvatar(player: p),
      title: PlayerName(player: p),
      subtitle: Text([playerLine(p), if (p.area != null) p.area!].join(' · '),
          style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
      trailing: switch (status) {
        'friends' || 'accepted' => const Icon(Icons.check_circle, color: HsColors.cyan),
        'sent' || 'pending' => const Text('SENT', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
        _ => IconButton(
            icon: const Icon(Icons.person_add_alt, color: HsColors.cyan),
            onPressed: () async {
              try {
                final r = await ref.read(socialRepositoryProvider).sendRequest(p.id);
                setState(() => _sent[p.id] = r);
                refreshSocial(ref);
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
              }
            },
          ),
      },
    );
  }
}
