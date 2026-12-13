import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/system_dialog.dart';
import '../../game/data/game_repository.dart';
import '../../game/presentation/reward_presenter.dart';
import '../data/journal_repository.dart';

/// Opens the editor for a new entry of [kind] (asks for the type when null).
Future<void> newJournalEntry(BuildContext context, WidgetRef ref, {String? kind}) async {
  kind ??= await showModalBottomSheet<String>(
    context: context,
    backgroundColor: HsColors.surface,
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('NEW ENTRY', style: TextStyle(color: HsColors.cyan, letterSpacing: 3, fontWeight: FontWeight.w700)),
        ),
        for (final e in journalKindNames.entries)
          ListTile(
            title: Text(e.value),
            subtitle: Text(switch (e.key) {
              'free' => '50+ words, any language. +60 WIS',
              'guided' => 'Three short prompts. +60 WIS',
              'weekly' => 'Look back at your week. +120 WIS once a week',
              _ => 'Write it down, look back later. +80 WIS',
            }),
            onTap: () => Navigator.pop(context, e.key),
          ),
      ]),
    ),
  );
  if (kind == null || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => JournalEditor(kind: kind!)));
}

class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  Future<void> _deleteAll(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Delete every journal entry?'),
        content: const Text('This cannot be undone. XP you already earned stays.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE ALL', style: TextStyle(color: HsColors.danger)),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final n = await ref.read(journalRepositoryProvider).deleteAll();
    ref.invalidate(journalProvider);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted $n entries.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(journalProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('JOURNAL'),
        actions: [
          PopupMenuButton<String>(
            color: HsColors.surfaceHigh,
            onSelected: (_) => _deleteAll(context, ref),
            itemBuilder: (_) => const [PopupMenuItem(value: 'all', child: Text('Delete all entries'))],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => newJournalEntry(context, ref),
        icon: const Icon(Icons.edit),
        label: const Text('WRITE'),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(onPressed: () => ref.invalidate(journalProvider), child: const Text('Could not load. Tap to retry.')),
        ),
        data: (list) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          const Row(children: [
            Icon(Icons.lock_outline, size: 16, color: HsColors.textDim),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Private. Only you can read your entries: the admin does not read them, and they are never '
                'shown to anyone or used for anything but your own XP count.',
                style: TextStyle(color: HsColors.textDim, fontSize: 12, height: 1.4),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Text('No entries yet. Write your first one: what went well today?',
                  textAlign: TextAlign.center, style: TextStyle(color: HsColors.textDim)),
            ),
          for (final e in list)
            Card(
              color: HsColors.surface,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(e.title ?? journalKindNames[e.kind]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${e.day} · ${e.words} words${e.verified ? '' : ' · no XP'}\n${e.preview}',
                    maxLines: 3, overflow: TextOverflow.ellipsis),
                isThreeLine: true,
                trailing: e.kind == 'decision' && e.outcome == null && e.reviewOn != null
                    ? const Icon(Icons.schedule, color: HsColors.gold, size: 18)
                    : null,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => JournalEditor(entry: e))),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Write a new entry, or read/edit an existing one.
class JournalEditor extends ConsumerStatefulWidget {
  const JournalEditor({super.key, this.kind = 'free', this.entry});
  final String kind;
  final JournalEntry? entry;

  @override
  ConsumerState<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<JournalEditor> {
  late final String _kind = widget.entry?.kind ?? widget.kind;
  late final _body = TextEditingController(text: widget.entry?.body ?? '');
  late final _outcome = TextEditingController(text: widget.entry?.outcome ?? '');
  late final Map<String, TextEditingController> _answers = {
    for (final p in journalPrompts[_kind]!) p.$1: TextEditingController(text: widget.entry?.answers[p.$1] ?? ''),
  };
  DateTime? _reviewOn;
  bool _saving = false;

  // Typing-time measurement: gaps under 5 s between edits count as writing time.
  DateTime? _lastEdit;
  double _typingSeconds = 0;
  int _pasted = 0;
  final _lengths = <TextEditingController, int>{};

  bool get _isNew => widget.entry == null;

  @override
  void initState() {
    super.initState();
    for (final c in [_body, ..._answers.values]) {
      _lengths[c] = c.text.length;
      c.addListener(() => _onEdit(c));
    }
    if (_kind == 'decision' && _isNew) _reviewOn = DateTime.now().add(const Duration(days: 30));
  }

  void _onEdit(TextEditingController c) {
    final now = DateTime.now();
    final prev = _lengths[c] ?? 0;
    final delta = c.text.length - prev;
    _lengths[c] = c.text.length;
    if (delta > 25) _pasted += delta; // a big jump in one edit = paste
    if (_lastEdit != null) {
      final gap = now.difference(_lastEdit!).inMilliseconds / 1000;
      if (gap < 5) _typingSeconds += gap;
    }
    _lastEdit = now;
    setState(() {});
  }

  int get _words {
    final all = [_body.text, ..._answers.values.map((c) => c.text)].join(' ').trim();
    return all.isEmpty ? 0 : all.split(RegExp(r'\s+')).length;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(journalRepositoryProvider);
    final answers = {for (final e in _answers.entries) e.key: e.value.text.trim()};
    try {
      if (_isNew) {
        final r = await repo.submit(
          kind: _kind,
          body: _body.text.trim(),
          answers: answers,
          typingSeconds: _typingSeconds.round(),
          pastedChars: _pasted,
          reviewOn: _reviewOn,
        );
        ref.invalidate(journalProvider);
        refreshGame(ref);
        if (!mounted) return;
        if (r.awards.isNotEmpty) {
          await presentRewards(context, ref, r.awards);
        } else {
          await showSystemDialog(context,
              title: r.verified ? 'SAVED' : 'SAVED · NO XP',
              accent: r.verified ? HsColors.cyan : HsColors.gold,
              body: Text(r.verified ? 'Entry saved. Daily journal XP already earned.' : r.reason ?? '',
                  textAlign: TextAlign.center));
        }
      } else {
        await repo.update(widget.entry!.id,
            body: _body.text.trim(),
            answers: answers,
            outcome: _kind == 'decision' && _outcome.text.trim().isNotEmpty ? _outcome.text.trim() : null);
        ref.invalidate(journalProvider);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
      }
    }
  }

  Future<void> _delete() async {
    await ref.read(journalRepositoryProvider).delete(widget.entry!.id);
    ref.invalidate(journalProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final prompts = journalPrompts[_kind]!;
    return Scaffold(
      appBar: AppBar(
        title: Text(journalKindNames[_kind]!),
        actions: [
          if (!_isNew) IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (prompts.isEmpty)
          TextField(
            controller: _body,
            maxLines: null,
            minLines: 10,
            decoration: const InputDecoration(
              hintText: 'Write freely: English, Urdu or Roman Urdu. Aaj kya hua? Kaisa mehsoos hua?',
            ),
          ),
        for (final p in prompts) ...[
          Text(p.$2, style: const TextStyle(color: HsColors.cyan, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(controller: _answers[p.$1], maxLines: null, minLines: 2),
          const SizedBox(height: 16),
        ],
        if (_kind == 'decision' && _isNew)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Look back on'),
            subtitle: Text(_reviewOn?.toIso8601String().substring(0, 10) ?? '-'),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
                initialDate: _reviewOn,
              );
              if (d != null) setState(() => _reviewOn = d);
            },
          ),
        if (_kind == 'decision' && !_isNew) ...[
          Text('What actually happened?${widget.entry!.reviewOn != null ? ' (review on ${widget.entry!.reviewOn})' : ''}',
              style: const TextStyle(color: HsColors.gold, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(controller: _outcome, maxLines: null, minLines: 2),
        ],
        const SizedBox(height: 12),
        Text(
          _isNew ? '$_words words · write it yourself (pasted text earns no XP)' : '$_words words · editing does not change XP',
          style: const TextStyle(color: HsColors.textDim, fontSize: 12),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _saving || _words == 0 ? null : _save,
            child: Text(_saving ? 'SAVING...' : 'SAVE'),
          ),
        ),
      ),
    );
  }
}
