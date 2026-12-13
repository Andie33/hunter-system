import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../../core/share/share.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../../game/presentation/reward_presenter.dart';
import '../data/rewards_repository.dart';
import 'avatar_view.dart';

Color rarityColor(String r) => switch (r) {
      'common' => const Color(0xFF5BD68A),
      'rare' => HsColors.cyan,
      'epic' => HsColors.violet,
      'launch' => HsColors.gold,
      _ => HsColors.textDim,
    };

/// Opens one chest with a small reveal. Used here and from the Today tab.
Future<void> openChest(BuildContext context, WidgetRef ref, ChestInfo chest) async {
  final fx = ref.read(feedbackProvider.notifier);
  try {
    final r = await ref.read(rewardsRepositoryProvider).openChest(chest.id);
    ref.invalidate(rewardsProvider);
    if (!context.mounted) return;
    fx.play(Fx.open);
    if (r.award != null) {
      await presentReward(context, ref, r.award!, questTitle: 'Collection complete! Bonus XP');
      return;
    }
    final c = rarityColor(r.rarity!);
    await showSystemDialog(
      context,
      title: 'CHEST OPENED',
      accent: c,
      button: 'NICE',
      body: Column(children: [
        Icon(Icons.inventory_2_outlined, size: 44, color: c),
        const SizedBox(height: 10),
        Text(r.cosmetic!, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: c)),
        Text('${r.rarity!.toUpperCase()} · ${slotNames[r.slot] ?? r.slot}',
            style: const TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12)),
        const SizedBox(height: 10),
        const Text('Equip it in your avatar.', style: TextStyle(color: HsColors.textDim)),
      ]),
    );
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open. Try again.')));
  }
}

class _ChestTile extends StatelessWidget {
  const _ChestTile({required this.chest, required this.onTap});
  final ChestInfo chest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = rarityColor(chest.rarity);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 96,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withValues(alpha: 0.7)),
          boxShadow: [BoxShadow(color: c.withValues(alpha: 0.25), blurRadius: 12)],
        ),
        child: Column(children: [
          Icon(Icons.inventory_2, color: c, size: 34),
          const SizedBox(height: 6),
          Text(chest.rarity.toUpperCase(), style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          Text(switch (chest.source) { 'day' => 'Day cleared', 'boss' => 'Boss loot', 'dungeon' => 'Dungeon', _ => chest.source },
              style: const TextStyle(color: HsColors.textDim, fontSize: 10)),
        ]),
      ),
    );
  }
}

class TitlesChestsScreen extends ConsumerWidget {
  const TitlesChestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(rewardsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('TITLES & CHESTS')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: TextButton(onPressed: () => ref.invalidate(rewardsProvider), child: const Text('Retry'))),
        data: (r) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text('CHESTS', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Earned only, never sold. Clear a day, beat a boss or a dungeon to get one.',
              style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          const SizedBox(height: 10),
          if (r.chests.isEmpty)
            const Text('No chests waiting.', style: TextStyle(color: HsColors.textDim))
          else
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in r.chests) _ChestTile(chest: c, onTap: () => openChest(context, ref, c)),
            ]),
          const SizedBox(height: 24),
          const Text('TITLES', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Equip one. Its small XP bonus applies to every award.', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          const SizedBox(height: 8),
          for (final t in r.titles)
            Opacity(
              opacity: t.earned ? 1 : 0.45,
              child: Card(
                color: HsColors.surface,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: t.equipped ? HsColors.gold : Colors.transparent),
                ),
                child: ListTile(
                  leading: Icon(t.earned ? Icons.military_tech : Icons.lock_outline, color: t.earned ? HsColors.gold : HsColors.textDim),
                  title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${t.description}\n+${((t.mult - 1) * 100).round()}% ${t.stat == null ? 'all XP' : '${statNames[t.stat] ?? t.stat} XP'}'),
                  isThreeLine: true,
                  trailing: !t.earned
                      ? null
                      : TextButton(
                          onPressed: () async {
                            await ref.read(rewardsRepositoryProvider).equipTitle(t.equipped ? null : t.code);
                            ref.invalidate(rewardsProvider);
                            refreshGame(ref);
                          },
                          child: Text(t.equipped ? 'UNEQUIP' : 'EQUIP'),
                        ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class AvatarScreen extends ConsumerStatefulWidget {
  const AvatarScreen({super.key});

  @override
  ConsumerState<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends ConsumerState<AvatarScreen> {
  Map<String, String>? _cfg;
  String _slot = 'outfit';
  bool _saving = false;

  static const _rankOrder = {'E': 0, 'D': 1, 'C': 2, 'B': 3, 'A': 4, 'S': 5};

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(rewardsRepositoryProvider).saveAvatar(_cfg!);
      ref.invalidate(rewardsProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(rewardsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AVATAR')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: TextButton(onPressed: () => ref.invalidate(rewardsProvider), child: const Text('Retry'))),
        data: (r) {
          _cfg ??= {...defaultAvatar, ...r.avatar};
          final items = r.cosmetics.where((c) => c.slot == _slot).toList();
          return Column(children: [
            const SizedBox(height: 16),
            AvatarView(config: _cfg!, rank: r.rank, size: 170),
            const SizedBox(height: 4),
            Text('${r.rank}-Rank aura', style: TextStyle(color: rankColor(r.rank), fontSize: 12)),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final s in slotNames.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(label: Text(s.value), selected: _slot == s.key, onSelected: (_) => setState(() => _slot = s.key)),
                  ),
              ]),
            ),
            Expanded(
              child: GridView.count(
                padding: const EdgeInsets.all(16),
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.5,
                children: [
                  for (final c in items) _item(c, r.rank),
                ],
              ),
            ),
          ]);
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _cfg == null || _saving ? null : _save,
            child: Text(_saving ? 'SAVING...' : 'SAVE AVATAR'),
          ),
        ),
      ),
    );
  }

  Widget _item(Cosmetic c, String rank) {
    final rankOk = (_rankOrder[rank] ?? 0) >= (_rankOrder[c.minRank] ?? 0);
    final usable = c.owned && rankOk;
    final selected = _cfg![c.slot] == c.code;
    final col = rarityColor(c.rarity);
    final swatch = cosmeticColors[c.code];
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: usable
          ? () => setState(() => _cfg![c.slot] = c.code)
          : () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(!c.owned ? '${c.name}: find it in a chest.' : '${c.name}: unlocks at ${c.minRank}-Rank.'))),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: selected ? col.withValues(alpha: 0.15) : HsColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? col : col.withValues(alpha: 0.3)),
        ),
        child: Opacity(
          opacity: usable ? 1 : 0.4,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (swatch != null)
              Container(width: 18, height: 18, decoration: BoxDecoration(color: swatch, shape: BoxShape.circle))
            else if (!usable)
              const Icon(Icons.lock_outline, size: 16),
            const SizedBox(height: 4),
            Text(c.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            if (c.rarity != 'basic')
              Text(c.rarity, style: TextStyle(fontSize: 9, color: col, letterSpacing: 1)),
          ]),
        ),
      ),
    );
  }
}

/// End-of-day recap card, shareable as an image.
class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({super.key});

  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  final _key = GlobalKey();
  late final Future<(Map<String, dynamic>, Rewards)> _data = (() async {
    final repo = ref.read(rewardsRepositoryProvider);
    return (await repo.recap(), await ref.read(rewardsProvider.future));
  })();
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 3);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      final res = await sharePng(bytes!.buffer.asUint8List(), 'hunter-recap.png', 'My day in Hunter System');
      if (mounted && res != 'shared') {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res == 'downloaded' ? 'Saved the image to your downloads.' : 'Could not share on this device.')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('DAY RECAP')),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load the recap.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final (r, rw) = snap.data!;
          return ListView(padding: const EdgeInsets.all(16), children: [
            RepaintBoundary(key: _key, child: RecapCard(recap: r, avatar: rw.avatar)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _sharing ? null : _share,
              icon: const Icon(Icons.ios_share),
              label: const Text('SHARE'),
            ),
            const SizedBox(height: 8),
            const Text('Only what is on the card is shared. Journal and Deen never appear.',
                textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 12)),
          ]);
        },
      ),
    );
  }
}

class RecapCard extends StatelessWidget {
  const RecapCard({super.key, required this.recap, required this.avatar});
  final Map<String, dynamic> recap;
  final Map<String, String> avatar;

  @override
  Widget build(BuildContext context) {
    final p = recap['profile'] as Map<String, dynamic>;
    final rank = p['rank'] as String;
    final quests = (recap['quests'] as List).cast<String>();
    final bosses = (recap['bosses'] as List).cast<String>();
    final byStat = (recap['by_stat'] as Map).map((k, v) => MapEntry('$k', (v as num).toInt()));
    final defeated = <String>[
      ...bosses.map((b) => 'Boss: $b'),
      ...quests,
      if ((recap['workouts'] as num) > 0) '${recap['workouts']} workout${recap['workouts'] == 1 ? '' : 's'}',
      if ((recap['prs'] as num) > 0) '${recap['prs']} personal record${recap['prs'] == 1 ? '' : 's'}',
      if ((recap['focus_min'] as num) > 0) '${recap['focus_min']} min of focus',
      if ((recap['pages'] as num) > 0) '${recap['pages']} pages read',
      if ((recap['floors'] as num) > 0) '${recap['floors']} dungeon floor${recap['floors'] == 1 ? '' : 's'}',
    ];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF141A33), Color(0xFF0A0C14)]),
        border: Border.all(color: rankColor(rank).withValues(alpha: 0.8), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AvatarView(config: {...defaultAvatar, ...avatar}, rank: rank, size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p['name'] as String? ?? 'Hunter', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              Text('$rank-Rank · Level ${p['level']}${p['class'] != null ? ' · ${p['class']}' : ''}',
                  style: TextStyle(color: rankColor(rank), fontSize: 12)),
              if (p['title'] != null) Text('«${p['title']}»', style: const TextStyle(color: HsColors.gold, fontSize: 12)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Text('[ ${recap['day']} ]', textAlign: TextAlign.center, style: const TextStyle(color: HsColors.cyan, letterSpacing: 3, fontSize: 12)),
        const SizedBox(height: 6),
        Text('+${recap['xp']} XP', textAlign: TextAlign.center, style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: HsColors.cyan)),
        if ((recap['streak'] as num? ?? 0) > 0)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.local_fire_department, color: HsColors.gold, size: 16),
            Text(' ${recap['streak']}-day streak', style: const TextStyle(color: HsColors.gold)),
          ]),
        const SizedBox(height: 14),
        const Text('TODAY YOU DEFEATED', style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 11)),
        const SizedBox(height: 6),
        if (defeated.isEmpty)
          const Text('Nothing yet. The day is not over.', style: TextStyle(color: HsColors.textDim))
        else
          for (final d in defeated.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Icon(d.startsWith('Boss') ? Icons.whatshot : Icons.check, size: 14, color: d.startsWith('Boss') ? HsColors.danger : HsColors.cyan),
                const SizedBox(width: 8),
                Expanded(child: Text(d, style: const TextStyle(fontSize: 13))),
              ]),
            ),
        if (byStat.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in byStat.entries)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: HsColors.surfaceHigh, borderRadius: BorderRadius.circular(8)),
                child: Text('${e.key} +${e.value}', style: const TextStyle(fontSize: 11)),
              ),
          ]),
        ],
        const SizedBox(height: 14),
        const Text('HUNTER SYSTEM', textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, letterSpacing: 4, fontSize: 10)),
      ]),
    );
  }
}
