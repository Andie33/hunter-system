import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';

/// Journal types and their guided prompts (answers are stored by key).
const journalPrompts = <String, List<(String, String)>>{
  'free': [],
  'guided': [('win', "Today's win"), ('lesson', 'A lesson I learned'), ('focus', "Tomorrow's focus")],
  'weekly': [
    ('wins', 'Wins this week'),
    ('struggles', 'What was hard'),
    ('lessons', 'What I learned'),
    ('next', 'Next week I will...'),
  ],
  'decision': [
    ('decision', 'The decision I face'),
    ('options', 'My options'),
    ('why', 'What I choose and why'),
    ('expect', 'What I expect to happen'),
  ],
};

const journalKindNames = {
  'free': 'Free writing',
  'guided': 'Guided (win, lesson, focus)',
  'weekly': 'Weekly review',
  'decision': 'Decision journal',
};

class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.day,
    required this.kind,
    this.title,
    required this.body,
    required this.answers,
    required this.words,
    required this.verified,
    this.reviewOn,
    this.outcome,
  });
  final int id, words;
  final String day, kind, body;
  final String? title, reviewOn, outcome;
  final Map<String, String> answers;
  final bool verified;

  String get preview {
    final t = body.trim().isNotEmpty ? body : answers.values.join(' · ');
    return t.length > 120 ? '${t.substring(0, 120)}…' : t;
  }

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        id: (j['id'] as num).toInt(),
        day: j['day'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String?,
        body: j['body'] as String,
        answers: {for (final e in (j['answers'] as Map).entries) '${e.key}': '${e.value}'},
        words: (j['word_count'] as num).toInt(),
        verified: j['verified'] as bool,
        reviewOn: j['review_on'] as String?,
        outcome: j['outcome'] as String?,
      );
}

class JournalSubmit {
  const JournalSubmit({required this.verified, this.reason, required this.awards});
  final bool verified;
  final String? reason;
  final List<AwardResult> awards;
}

class JournalRepository {
  JournalRepository(this._db);
  final SupabaseClient _db;

  Future<List<JournalEntry>> entries() async {
    final rows = await _db.from('journal_entries').select().order('created_at', ascending: false).limit(200);
    return [for (final r in rows) JournalEntry.fromJson(r)];
  }

  Future<JournalSubmit> submit({
    required String kind,
    required String body,
    required Map<String, String> answers,
    required int typingSeconds,
    required int pastedChars,
    String? title,
    DateTime? reviewOn,
  }) async {
    final j = await _db.rpc('submit_journal_entry', params: {
      'p_kind': kind,
      'p_body': body,
      'p_answers': answers,
      'p_typing_seconds': typingSeconds,
      'p_pasted_chars': pastedChars,
      'p_title': title,
      'p_review_on': reviewOn?.toIso8601String().substring(0, 10),
    }) as Map<String, dynamic>;
    return JournalSubmit(
      verified: j['verified'] as bool,
      reason: j['reason'] as String?,
      awards: AwardResult.listFrom(j),
    );
  }

  Future<void> update(int id, {String? body, Map<String, String>? answers, String? outcome}) =>
      _db.from('journal_entries').update({
        'body': ?body,
        'answers': ?answers,
        'outcome': ?outcome,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);

  Future<void> delete(int id) => _db.from('journal_entries').delete().eq('id', id);

  Future<int> deleteAll() async => (await _db.rpc('delete_all_journal') as num).toInt();
}

/// Dev previews may replace this (HS_DEV builds only).
JournalRepository? devJournalRepository;

final journalRepositoryProvider = Provider<JournalRepository>((ref) => devJournalRepository ?? JournalRepository(ref.watch(supabaseProvider)));
final journalProvider = FutureProvider<List<JournalEntry>>((ref) => ref.watch(journalRepositoryProvider).entries());
