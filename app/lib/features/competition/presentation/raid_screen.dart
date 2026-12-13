import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/visibility/visibility.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../../core/widgets/system_panel.dart';
import '../../game/data/game_repository.dart';
import '../../game/presentation/reward_presenter.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/social_widgets.dart';
import '../data/competition_repository.dart';

/// Co-focus raid: focus together. If anyone leaves (switches app / closes it), the party loses the loot.
class RaidScreen extends ConsumerWidget {
  const RaidScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raid = ref.watch(raidProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('CO-FOCUS RAID')),
      body: SafeArea(
        child: raid.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: TextButton(onPressed: () => ref.invalidate(raidProvider), child: const Text('Could not load. Tap to retry.'))),
          data: (r) => switch (r?.status) {
            null => const _NewRaid(),
            'lobby' => _Lobby(r!),
            'active' => _Active(r!),
            _ => _Ended(r!),
          },
        ),
      ),
    );
  }
}

Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() f) async {
  try {
    await f();
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
  }
  ref.invalidate(raidProvider);
}

class _NewRaid extends ConsumerWidget {
  const _NewRaid();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(padding: const EdgeInsets.all(20), children: [
        const SystemPanel(
          title: 'RAID',
          child: Text(
            'Focus together with friends. Everyone who stays to the end gets focus XP, bonus loot XP and a chest.\n\n'
            'If anyone leaves the app before the timer ends, the raid fails and nobody gets the loot.',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 24),
        for (final m in const [25, 50])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FilledButton(
              onPressed: () => _run(context, ref, () => ref.read(competitionRepositoryProvider).createRaid(m)),
              child: Text('OPEN A $m-MINUTE RAID  ·  ${m == 50 ? 'RARE' : 'COMMON'} CHEST'),
            ),
          ),
      ]);
}

class _Members extends StatelessWidget {
  const _Members(this.r);
  final Raid r;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (p, joined) in r.members)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: PlayerAvatar(player: p),
            title: PlayerName(player: p),
            subtitle: Text(joined ? 'Ready' : 'Invited', style: TextStyle(color: joined ? HsColors.cyan : HsColors.textDim, fontSize: 12)),
          ),
      ]);
}

class _Lobby extends ConsumerWidget {
  const _Lobby(this.r);
  final Raid r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(competitionRepositoryProvider);
    final friends = (ref.watch(friendsBoardProvider).value?.rows ?? const []).where((b) => !b.me).map((b) => b.player).toList();
    final inRaid = {for (final (p, _) in r.members) p.id};
    final joined = r.members.where((m) => m.$2).length;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('${r.minutes}-MINUTE RAID', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 2)),
      const SizedBox(height: 4),
      const Text('Lobby', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
      const SizedBox(height: 12),
      _Members(r),
      if (r.host) ...[
        const SizedBox(height: 8),
        const Text('INVITE FRIENDS', style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12)),
        if (friends.isEmpty) const Text('Add friends in Social first.', style: TextStyle(color: HsColors.textDim)),
        for (final f in friends.where((f) => !inRaid.contains(f.id)))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: PlayerAvatar(player: f),
            title: PlayerName(player: f),
            trailing: IconButton(
              icon: const Icon(Icons.add_circle_outline, color: HsColors.cyan),
              onPressed: () => _run(context, ref, () async {
                final res = await repo.invite(f.id);
                if (context.mounted && res != 'joined') {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(switch (res) {
                    'declined' => '${f.name} can\'t make it right now.',
                    'busy' => '${f.name} is already in a raid.',
                    _ => 'Invite sent to ${f.name}.',
                  })));
                }
              }),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: joined < 2 ? null : () => _run(context, ref, () => repo.startRaid(r.id)),
          child: Text(joined < 2 ? 'INVITE AT LEAST ONE FRIEND' : 'START RAID ($joined HUNTERS)'),
        ),
      ] else if (r.invited)
        FilledButton(onPressed: () => _run(context, ref, () => repo.joinRaid(r.id)), child: const Text('JOIN RAID'))
      else
        const Text('Waiting for the host to start...', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => _run(context, ref, () => repo.leaveRaid(r.id)),
        child: Text(r.host ? 'Cancel raid' : 'Leave', style: const TextStyle(color: HsColors.textDim)),
      ),
    ]);
  }
}

class _Active extends ConsumerStatefulWidget {
  const _Active(this.r);
  final Raid r;

  @override
  ConsumerState<_Active> createState() => _ActiveState();
}

class _ActiveState extends ConsumerState<_Active> {
  Timer? _tick, _ping;
  void Function()? _stopListening;
  bool _claiming = false, _autoClaimed = false, _left = false;

  CompetitionRepository get _repo => ref.read(competitionRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _repo.ping(widget.r.id).ignore();
    _ping = Timer.periodic(const Duration(seconds: 30), (_) => _repo.ping(widget.r.id).ignore());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_remaining == Duration.zero && !_autoClaimed) {
        _autoClaimed = true;
        _claim();
      }
    });
    keepScreenOn(true);
    // Leaving the app = leaving the raid.
    _stopListening = listenPageHidden(() {
      if (_remaining > const Duration(seconds: 20)) _leave();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _ping?.cancel();
    _stopListening?.call();
    keepScreenOn(false);
    super.dispose();
  }

  Duration get _remaining {
    final r = widget.r.endsAt!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  Future<void> _leave() async {
    if (_left) return;
    _left = true;
    try {
      await _repo.leaveRaid(widget.r.id);
    } catch (_) {}
    if (mounted) ref.invalidate(raidProvider);
  }

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final (awards, chest) = await _repo.finishRaid(widget.r.id);
      if (mounted) {
        await presentRewards(context, ref, awards);
        if (mounted) {
          await showSystemDialog(context,
              title: 'RAID CLEARED',
              accent: HsColors.gold,
              body: Text('The whole party stayed. Shabash!\nEveryone got a ${chest.toUpperCase()} chest.', textAlign: TextAlign.center));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _claiming = false);
      refreshGame(ref);
      ref.invalidate(raidProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rem = _remaining;
    final total = widget.r.minutes * 60;
    final mm = rem.inMinutes.toString().padLeft(2, '0');
    final ss = (rem.inSeconds % 60).toString().padLeft(2, '0');
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 8),
      Center(
        child: SizedBox(
          width: 200,
          height: 200,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox(
              width: 200,
              height: 200,
              child: CircularProgressIndicator(
                value: 1 - rem.inSeconds / total,
                strokeWidth: 8,
                color: HsColors.violet,
                backgroundColor: HsColors.surfaceHigh,
              ),
            ),
            Text(rem == Duration.zero ? 'DONE' : '$mm:$ss', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      const Text('Stay in the app (the screen stays on). If anyone leaves, the party loses the loot.',
          textAlign: TextAlign.center, style: TextStyle(color: HsColors.danger)),
      const SizedBox(height: 12),
      _Members(widget.r),
      const SizedBox(height: 12),
      if (rem == Duration.zero)
        FilledButton(onPressed: _claiming ? null : _claim, child: const Text('CLAIM LOOT'))
      else
        TextButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Abandon the raid?'),
                content: const Text('The raid fails for everyone and nobody gets the loot.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('STAY')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('ABANDON', style: TextStyle(color: HsColors.danger))),
                ],
              ),
            );
            if (ok == true) await _leave();
          },
          child: const Text('Abandon', style: TextStyle(color: HsColors.danger)),
        ),
    ]);
  }
}

class _Ended extends ConsumerWidget {
  const _Ended(this.r);
  final Raid r;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(padding: const EdgeInsets.all(20), children: [
        SystemPanel(
          title: r.status == 'done' ? 'RAID CLEARED' : 'RAID FAILED',
          accent: r.status == 'done' ? HsColors.gold : HsColors.danger,
          child: Text(
            r.status == 'done'
                ? 'Everyone stayed to the end. Loot collected.'
                : '${r.failedBy ?? 'Someone'} left early. The loot is lost. Try again: shorter raids are easier.',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 20),
        for (final m in const [25, 50])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              onPressed: () => _run(context, ref, () => ref.read(competitionRepositoryProvider).createRaid(m)),
              child: Text('NEW $m-MINUTE RAID'),
            ),
          ),
      ]);
}
