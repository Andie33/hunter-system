import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';

class Subtask {
  const Subtask({required this.id, required this.title, required this.done});
  final int id;
  final String title;
  final bool done;
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.dueDay,
    required this.postpones,
    required this.isBoss,
    required this.hp,
    required this.maxHp,
    required this.bossDays,
    required this.subtasks,
  });
  final int id, postpones, hp, maxHp, bossDays;
  final String title, dueDay;
  final bool isBoss;
  final List<Subtask> subtasks;

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: (j['id'] as num).toInt(),
        title: j['title'] as String,
        dueDay: j['due_day'] as String,
        postpones: (j['postpones'] as num).toInt(),
        isBoss: j['is_boss'] as bool,
        hp: (j['hp'] as num).toInt(),
        maxHp: (j['max_hp'] as num).toInt(),
        bossDays: (j['boss_days'] as num?)?.toInt() ?? 0,
        subtasks: [
          for (final s in j['subtasks'] as List)
            Subtask(id: (s['id'] as num).toInt(), title: s['title'] as String, done: s['done'] as bool),
        ],
      );
}

class HitResult {
  const HitResult({required this.damage, required this.crit, this.award});
  final int damage;
  final bool crit;
  final AwardResult? award;
}

class TasksRepository {
  TasksRepository(this._db);
  final SupabaseClient _db;

  Future<List<TaskItem>> tasks() async =>
      [for (final t in await _db.rpc('my_tasks') as List) TaskItem.fromJson(t as Map<String, dynamic>)];
  Future<void> add(String title, {DateTime? due}) =>
      _db.rpc('add_task', params: {'p_title': title, 'p_due': due?.toIso8601String().substring(0, 10)});
  Future<void> postpone(int id) => _db.rpc('postpone_task', params: {'p_id': id});
  Future<void> drop(int id) => _db.rpc('drop_task', params: {'p_id': id});
  Future<void> addStep(int task, String title) => _db.rpc('add_subtask', params: {'p_task': task, 'p_title': title});

  Future<HitResult> completeStep(int id) async {
    final j = await _db.rpc('complete_subtask', params: {'p_id': id}) as Map<String, dynamic>;
    return HitResult(
      damage: (j['damage'] as num).toInt(),
      crit: j['crit'] as bool,
      award: j['award'] == null ? null : AwardResult.fromJson(j['award'] as Map<String, dynamic>),
    );
  }

  /// Returns the award (null when daily task XP is used up) and whether a boss died.
  Future<(AwardResult?, bool)> complete(int id) async {
    final j = await _db.rpc('complete_task', params: {'p_id': id}) as Map<String, dynamic>;
    return (j['award'] == null ? null : AwardResult.fromJson(j['award'] as Map<String, dynamic>), j['boss'] as bool);
  }
}

/// Dev previews may replace this (HS_DEV builds only).
TasksRepository? devTasksRepository;

final tasksRepositoryProvider = Provider<TasksRepository>((ref) => devTasksRepository ?? TasksRepository(ref.watch(supabaseProvider)));
final tasksProvider = FutureProvider<List<TaskItem>>((ref) => ref.watch(tasksRepositoryProvider).tasks());
