import 'package:adhan/adhan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../data/deen_repository.dart';
import '../../../core/widgets/motion.dart';

Color get _green => HsColors.current.isLight ? const Color(0xFF1E8E4E) : const Color(0xFF5BD68A);

/// Private Deen tracker. No XP, no ranks, never shown to anyone else.
class DeenScreen extends ConsumerWidget {
  const DeenScreen({super.key});

  Future<void> _deleteAll(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Delete all Deen data?'),
        content: const Text('Salah, Quran, hifz, adhkar, tasbeeh, fasts and good deeds. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('DELETE', style: TextStyle(color: HsColors.danger))),
        ],
      ),
    );
    if (yes != true) return;
    await ref.read(deenRepositoryProvider).deleteAll();
    ref.invalidate(deenProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(deenProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('DEEN'),
        actions: [
          PopupMenuButton<String>(
            color: HsColors.surfaceHigh,
            onSelected: (v) async {
              if (v == 'delete') return _deleteAll(context, ref);
              final d = data.value;
              if (d == null) return;
              await ref.read(deenRepositoryProvider).saveSettings(madhab: d.madhab == 'hanafi' ? 'shafi' : 'hanafi');
              ref.invalidate(deenProvider);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'madhab',
                child: Text('Asr: ${data.value?.madhab == 'shafi' ? 'switch to Hanafi' : 'switch to Shafi / standard'}'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Delete all Deen data')),
            ],
          ),
        ],
      ),
      body: data.when(
        loading: () => const HsLoader(),
        error: (_, _) => Center(
          child: TextButton(onPressed: () => ref.invalidate(deenProvider), child: const Text('Could not load. Tap to retry.')),
        ),
        data: (d) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
          Row(children: [
            Icon(Icons.lock_outline, size: 16, color: HsColors.textDim),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Only you can see this. It earns no XP and never appears on profiles, ladders or feeds. '
                'The admin does not read it.',
                style: TextStyle(color: HsColors.textDim, fontSize: 12, height: 1.4),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          _PrayerTimesCard(d: d),
          const SizedBox(height: 16),
          _SalahCard(d: d),
          const SizedBox(height: 16),
          _InsightsCard(d: d),
          const SizedBox(height: 16),
          _AdhkarCard(d: d),
          const SizedBox(height: 16),
          _TasbeehCard(d: d),
          const SizedBox(height: 16),
          _QuranCard(d: d),
          const SizedBox(height: 16),
          _HifzCard(d: d),
          const SizedBox(height: 16),
          _FastCard(d: d),
          const SizedBox(height: 16),
          _DeedsCard(d: d),
        ]),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HsColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _green.withValues(alpha: 0.3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(title, style: TextStyle(color: _green, letterSpacing: 2, fontWeight: FontWeight.w700, fontSize: 12))),
            ?trailing,
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

PrayerTimes _times(DeenData d) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 5));
  final params = CalculationMethod.karachi.getParameters()..madhab = d.madhab == 'shafi' ? Madhab.shafi : Madhab.hanafi;
  return PrayerTimes.utcOffset(Coordinates(d.lat, d.lng), DateComponents(now.year, now.month, now.day), params,
      const Duration(hours: 5));
}

String _hm(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}

class _PrayerTimesCard extends StatelessWidget {
  const _PrayerTimesCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context) {
    final t = _times(d);
    final now = DateTime.now().toUtc().add(const Duration(hours: 5));
    final list = {'fajr': t.fajr, 'sunrise': t.sunrise, 'dhuhr': t.dhuhr, 'asr': t.asr, 'maghrib': t.maghrib, 'isha': t.isha};
    String? next;
    for (final e in list.entries) {
      if (e.key != 'sunrise' && e.value.isAfter(now)) {
        next = e.key;
        break;
      }
    }
    return _Card(
      title: 'PRAYER TIMES · ${d.place.toUpperCase()}',
      child: Column(children: [
        for (final e in list.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(
                child: Text(e.key == 'sunrise' ? 'Sunrise' : prayerNames[e.key]!,
                    style: TextStyle(
                        color: e.key == 'sunrise' ? HsColors.textDim : null,
                        fontWeight: e.key == next ? FontWeight.w800 : FontWeight.normal)),
              ),
              if (e.key == next)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text('in ${_left(e.value.difference(now))}', style: TextStyle(color: _green, fontSize: 12)),
                ),
              Text(_hm(e.value), style: TextStyle(fontWeight: e.key == next ? FontWeight.w800 : FontWeight.normal)),
            ]),
          ),
        const SizedBox(height: 4),
        Text('Karachi method · ${d.madhab == 'shafi' ? 'standard' : 'Hanafi'} Asr',
            style: TextStyle(color: HsColors.textDim, fontSize: 11)),
      ]),
    );
  }

  String _left(Duration x) => x.inHours > 0 ? '${x.inHours}h ${x.inMinutes % 60}m' : '${x.inMinutes}m';
}

class _SalahCard extends ConsumerWidget {
  const _SalahCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = d.salah[pktDay()] ?? {};
    return _Card(
      title: 'SALAH TODAY',
      child: Column(children: [
        for (final p in prayers)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 64, child: Text(prayerNames[p]!, style: const TextStyle(fontWeight: FontWeight.w600))),
              Expanded(
                child: Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final s in const [('on_time', 'On time'), ('late', 'Late'), ('qaza', 'Qaza')])
                    ChoiceChip(
                      label: Text(s.$2, style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      selected: today[p]?.$1 == s.$1,
                      selectedColor: _green.withValues(alpha: 0.25),
                      onSelected: (on) async {
                        await ref.read(deenRepositoryProvider).setSalah(p, on ? s.$1 : null, today[p]?.$2 ?? false);
                        ref.invalidate(deenProvider);
                      },
                    ),
                ]),
              ),
              Tooltip(
                message: 'Jamaat',
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.groups_outlined, color: today[p]?.$2 == true ? _green : HsColors.textDim),
                  onPressed: today[p] == null
                      ? null
                      : () async {
                          await ref.read(deenRepositoryProvider).setSalah(p, today[p]!.$1, !today[p]!.$2);
                          ref.invalidate(deenProvider);
                        },
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _InsightsCard extends StatelessWidget {
  const _InsightsCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context) {
    var onTime = 0, prayed = 0, jamaat = 0;
    for (final day in d.salah.values) {
      for (final v in day.values) {
        if (v.$1 != 'missed') prayed++;
        if (v.$1 == 'on_time') onTime++;
        if (v.$2) jamaat++;
      }
    }
    final khatam = d.quranPagesTotal / 604;
    Widget stat(String v, String l) => Expanded(
          child: Column(children: [
            Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _green)),
            Text(l, textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim, fontSize: 11)),
          ]),
        );
    return _Card(
      title: 'YOUR WEEK',
      child: Column(children: [
        Row(children: [
          stat('$prayed/35', 'prayers logged'),
          stat('$onTime', 'on time'),
          stat('$jamaat', 'in jamaat'),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          stat('${d.quranPagesMonth}', 'Quran pages this month'),
          stat('${khatam.floor()}', 'khatam${khatam.floor() == 1 ? '' : 's'}'),
          stat('${d.fasts.length}', 'fasts this month'),
        ]),
        const SizedBox(height: 10),
        Text(
          prayed == 0
              ? 'Start with one prayer today. Allah loves small deeds done consistently.'
              : onTime >= 25
                  ? 'MashaAllah, a strong week. Keep it steady.'
                  : 'Every prayer counts. Try one more on time tomorrow.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
      ]),
    );
  }
}

class _AdhkarCard extends ConsumerWidget {
  const _AdhkarCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> set({bool? m, bool? e}) async {
      await ref.read(deenRepositoryProvider).setAdhkar(morning: m ?? d.adhkar.morning, evening: e ?? d.adhkar.evening);
      ref.invalidate(deenProvider);
    }

    return _Card(
      title: 'ADHKAR',
      child: Column(children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: d.adhkar.morning,
          activeColor: _green,
          title: const Text('Morning adhkar'),
          onChanged: (v) => set(m: v),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: d.adhkar.evening,
          activeColor: _green,
          title: const Text('Evening adhkar'),
          onChanged: (v) => set(e: v),
        ),
      ]),
    );
  }
}

class _TasbeehCard extends ConsumerStatefulWidget {
  const _TasbeehCard({required this.d});
  final DeenData d;

  @override
  ConsumerState<_TasbeehCard> createState() => _TasbeehCardState();
}

class _TasbeehCardState extends ConsumerState<_TasbeehCard> {
  static const _dhikr = ['SubhanAllah', 'Alhamdulillah', 'Allahu Akbar', 'Astaghfirullah', 'Durood'];
  String _sel = _dhikr.first;
  late final Map<String, int> _counts = {...widget.d.tasbeeh};
  int _unsaved = 0;

  Future<void> _save() async {
    if (_unsaved == 0) return;
    _unsaved = 0;
    await ref.read(deenRepositoryProvider).setTasbeeh(_sel, _counts[_sel] ?? 0);
  }

  @override
  void dispose() {
    _save();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = _counts[_sel] ?? 0;
    return _Card(
      title: 'TASBEEH',
      trailing: TextButton(
        onPressed: () async {
          setState(() => _counts[_sel] = 0);
          _unsaved = 1;
          await _save();
        },
        child: const Text('Reset'),
      ),
      child: Column(children: [
        Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
          for (final x in _dhikr)
            ChoiceChip(
              label: Text(x, style: const TextStyle(fontSize: 12)),
              selected: _sel == x,
              selectedColor: _green.withValues(alpha: 0.25),
              onSelected: (_) async {
                await _save();
                setState(() => _sel = x);
              },
            ),
        ]),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () {
            setState(() => _counts[_sel] = n + 1);
            _unsaved++;
            if (_unsaved >= 11 || (n + 1) % 33 == 0) _save();
          },
          child: Container(
            width: 150,
            height: 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _green, width: 2),
              color: _green.withValues(alpha: 0.08),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$n', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900)),
              Text('of ${((n ~/ 33) + 1) * 33}', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text('Tap the circle to count', style: TextStyle(color: HsColors.textDim, fontSize: 11)),
      ]),
    );
  }
}

class _QuranCard extends ConsumerWidget {
  const _QuranCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> log() async {
      final pages = TextEditingController();
      final juz = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: HsColors.surface,
          title: const Text('Quran reading'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: pages, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pages read')),
            TextField(controller: juz, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Juz (optional)')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('SAVE')),
          ],
        ),
      );
      final p = int.tryParse(pages.text.trim());
      if (ok != true || p == null || p < 1 || p > 604) return;
      final j = int.tryParse(juz.text.trim());
      await ref.read(deenRepositoryProvider).logQuran(p, j != null && j >= 1 && j <= 30 ? j : null);
      ref.invalidate(deenProvider);
    }

    final progress = (d.quranPagesTotal % 604) / 604;
    return _Card(
      title: 'QURAN',
      trailing: TextButton(onPressed: log, child: const Text('+ Log pages')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Today: ${d.quranToday} pages', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: HsColors.surfaceHigh, color: _green),
        ),
        const SizedBox(height: 4),
        Text('Current khatam: ${d.quranPagesTotal % 604} / 604 pages', style: TextStyle(color: HsColors.textDim, fontSize: 12)),
      ]),
    );
  }
}

class _HifzCard extends ConsumerWidget {
  const _HifzCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> add() async {
      var surah = 114;
      final from = TextEditingController(text: '1');
      final to = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, set) => AlertDialog(
            backgroundColor: HsColors.surface,
            title: const Text('Add to hifz'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButton<int>(
                isExpanded: true,
                value: surah,
                items: [
                  for (var i = 1; i <= 114; i++) DropdownMenuItem(value: i, child: Text('$i. ${surahNames[i - 1]}')),
                ],
                onChanged: (v) => set(() => surah = v ?? surah),
              ),
              Row(children: [
                Expanded(child: TextField(controller: from, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'From ayah'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: to, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'To ayah'))),
              ]),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
              TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('ADD')),
            ],
          ),
        ),
      );
      final f = int.tryParse(from.text) ?? 1;
      final t = int.tryParse(to.text) ?? f;
      if (ok != true || f < 1 || t < f) return;
      await ref.read(deenRepositoryProvider).addHifz(surah, f, t);
      ref.invalidate(deenProvider);
    }

    const statuses = {'learning': 'Learning', 'memorised': 'Memorised', 'revising': 'Revising'};
    return _Card(
      title: 'HIFZ',
      trailing: TextButton(onPressed: add, child: const Text('+ Add')),
      child: d.hifz.isEmpty
          ? Text('Track the surahs you are memorising.', style: TextStyle(color: HsColors.textDim))
          : Column(children: [
              for (final h in d.hifz)
                Row(children: [
                  Expanded(
                    child: Text('${surahNames[(h['surah'] as num).toInt() - 1]}  ${h['ayah_from']}-${h['ayah_to']}'),
                  ),
                  PopupMenuButton<String>(
                    color: HsColors.surfaceHigh,
                    initialValue: h['status'] as String,
                    onSelected: (v) async {
                      final id = (h['id'] as num).toInt();
                      if (v == 'remove') {
                        await ref.read(deenRepositoryProvider).deleteHifz(id);
                      } else {
                        await ref.read(deenRepositoryProvider).setHifzStatus(id, v);
                      }
                      ref.invalidate(deenProvider);
                    },
                    itemBuilder: (_) => [
                      for (final s in statuses.entries) PopupMenuItem(value: s.key, child: Text(s.value)),
                      const PopupMenuItem(value: 'remove', child: Text('Remove')),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(statuses[h['status']]!,
                          style: TextStyle(color: h['status'] == 'memorised' ? _green : HsColors.gold, fontSize: 12)),
                    ),
                  ),
                ]),
            ]),
    );
  }
}

class _FastCard extends ConsumerWidget {
  const _FastCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = d.fasts[pktDay()];
    return _Card(
      title: 'FASTING',
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final k in const [('ramadan', 'Ramadan'), ('sunnah', 'Sunnah'), ('nafl', 'Nafl'), ('qaza', 'Qaza')])
          ChoiceChip(
            label: Text(k.$2),
            selected: today == k.$1,
            selectedColor: _green.withValues(alpha: 0.25),
            onSelected: (on) async {
              await ref.read(deenRepositoryProvider).setFast(on ? k.$1 : null);
              ref.invalidate(deenProvider);
            },
          ),
      ]),
    );
  }
}

class _DeedsCard extends ConsumerWidget {
  const _DeedsCard({required this.d});
  final DeenData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> add() async {
      final c = TextEditingController();
      final note = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: HsColors.surface,
          title: const Text('A good deed'),
          content: TextField(
            controller: c,
            autofocus: true,
            maxLength: 200,
            decoration: const InputDecoration(hintText: 'No amounts needed. Allah knows.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
            TextButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('SAVE')),
          ],
        ),
      );
      if (note == null || note.isEmpty) return;
      await ref.read(deenRepositoryProvider).addDeed(note);
      ref.invalidate(deenProvider);
    }

    return _Card(
      title: 'SADAQAH & GOOD DEEDS',
      trailing: TextButton(onPressed: add, child: const Text('+ Add')),
      child: d.deeds.isEmpty
          ? Text('A private list, between you and Allah.', style: TextStyle(color: HsColors.textDim))
          : Column(children: [
              for (final x in d.deeds)
                Dismissible(
                  key: ValueKey(x['id']),
                  onDismissed: (_) async {
                    await ref.read(deenRepositoryProvider).deleteDeed((x['id'] as num).toInt());
                    ref.invalidate(deenProvider);
                  },
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(x['note'] as String),
                    subtitle: Text(x['day'] as String),
                  ),
                ),
            ]),
    );
  }
}
