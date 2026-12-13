import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/system_panel.dart';
import '../data/social_repository.dart';
import 'social_tab.dart';
import 'social_widgets.dart';

/// Party (3-5 friends): shared streak when everyone clears, and vows the party witnesses.
class PartyView extends ConsumerWidget {
  const PartyView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final party = ref.watch(partyProvider);
    return RefreshIndicator(
      onRefresh: () async => refreshSocial(ref),
      child: party.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: TextButton(onPressed: () => refreshSocial(ref), child: const Text('Could not load. Tap to retry.'))),
        data: (p) => p == null ? const _NoParty() : _PartyBody(p),
      ),
    );
  }
}

class _NoParty extends ConsumerStatefulWidget {
  const _NoParty();

  @override
  ConsumerState<_NoParty> createState() => _NoPartyState();
}

class _NoPartyState extends ConsumerState<_NoParty> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        SystemPanel(
          title: 'PARTY',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Form a party of 3-5 friends.', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
              'Your party streak grows only on days when everyone clears their quests. '
              'Make vows and your party holds you to them.',
              style: TextStyle(color: HsColors.textDim),
            ),
            const SizedBox(height: 14),
            TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(labelText: 'Party name')),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                final n = _name.text.trim();
                if (n.length < 2) return;
                runSocial(context, ref, () => ref.read(socialRepositoryProvider).createParty(n),
                    done: 'Party formed. Add friends from the Friends tab.');
              },
              child: const Text('FORM PARTY'),
            ),
          ]),
        ),
      ]);
}

class _PartyBody extends ConsumerWidget {
  const _PartyBody(this.p);
  final Party p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(socialRepositoryProvider);
    final active = p.vows.where((v) => v.status == 'active').toList();
    final ended = p.vows.where((v) => v.status != 'active').toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      Row(children: [
        Expanded(child: Text(p.name.toUpperCase(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 2))),
        const Icon(Icons.local_fire_department, color: Colors.orange),
        Text(' ${p.streak}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      ]),
      Text(p.streak == 0 ? 'Party streak starts when everyone clears a day.' : '${p.streak}-day party streak. Nobody break it.',
          style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
      const SizedBox(height: 12),
      for (final m in p.members)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: PlayerAvatar(player: m.player),
          title: PlayerName(player: m.player),
          subtitle: Text(playerLine(m.player), style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
          trailing: m.cleared
              ? const Icon(Icons.check_circle, color: HsColors.gold)
              : Text('${m.questsDone}/3', style: const TextStyle(color: HsColors.textDim)),
        ),
      if (p.members.length < 5)
        const Text('Add friends from the Friends tab (tap a friend > Add to my party).',
            style: TextStyle(color: HsColors.textDim, fontSize: 12)),
      const SizedBox(height: 16),
      Row(children: [
        const Expanded(child: Text('VOWS', style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12, fontWeight: FontWeight.w700))),
        TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('MAKE A VOW'),
          onPressed: () => _makeVow(context, ref),
        ),
      ]),
      if (active.isEmpty) const Text('No active vows.', style: TextStyle(color: HsColors.textDim)),
      for (final v in active)
        Card(
          color: HsColors.surface,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(v.text, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${v.mine ? 'Your vow' : v.owner} · day ${v.done}/${v.days}',
                  style: const TextStyle(color: HsColors.textDim, fontSize: 12)),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: v.done / v.days, color: HsColors.gold, backgroundColor: HsColors.surfaceHigh),
              if (v.mine)
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                    onPressed: () => runSocial(context, ref, () => repo.breakVow(v.id), done: 'Honesty counts. Try again.'),
                    child: const Text('I BROKE IT', style: TextStyle(color: HsColors.textDim)),
                  ),
                  if (v.checkedToday)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('KEPT TODAY', style: TextStyle(color: HsColors.gold, fontWeight: FontWeight.w700)),
                    )
                  else
                    TextButton(
                      onPressed: () => runSocial(context, ref, () => repo.checkinVow(v.id), done: 'Vow kept today. Shabash!'),
                      child: const Text('KEPT TODAY'),
                    ),
                ]),
            ]),
          ),
        ),
      if (ended.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final v in ended)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(v.status == 'kept' ? Icons.verified : Icons.heart_broken,
                color: v.status == 'kept' ? HsColors.gold : HsColors.textDim),
            title: Text(v.text),
            subtitle: Text('${v.mine ? 'You' : v.owner} · ${v.status}', style: const TextStyle(color: HsColors.textDim)),
          ),
      ],
      const SizedBox(height: 24),
      TextButton(
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Leave party?'),
              content: const Text('Your vows stay in your history.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('LEAVE')),
              ],
            ),
          );
          if (ok == true && context.mounted) await runSocial(context, ref, repo.leaveParty);
        },
        child: const Text('Leave party', style: TextStyle(color: HsColors.textDim)),
      ),
    ]);
  }

  Future<void> _makeVow(BuildContext context, WidgetRef ref) async {
    final text = TextEditingController();
    var days = 7;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: const Text('Make a vow'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: text,
              maxLength: 100,
              decoration: const InputDecoration(hintText: 'e.g. No phone in bed'),
            ),
            const Text('Check in every day. Miss a day and your party is told.',
                style: TextStyle(color: HsColors.textDim, fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final d in const [3, 7, 14, 30])
                ChoiceChip(label: Text('$d days'), selected: days == d, onSelected: (_) => setState(() => days = d)),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('VOW')),
          ],
        ),
      ),
    );
    final t = text.text.trim();
    text.dispose();
    if (ok == true && t.length >= 3 && context.mounted) {
      await runSocial(context, ref, () => ref.read(socialRepositoryProvider).makeVow(t, days), done: 'Vow made. Your party is watching.');
    }
  }
}
