import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';

class Dungeon {
  const Dungeon({
    required this.code,
    required this.name,
    required this.description,
    required this.stat,
    required this.floors,
    required this.dailyTask,
    required this.bossTask,
    required this.floorXp,
    required this.rewardXp,
    this.title,
    required this.minRank,
    required this.locked,
    required this.clearedBefore,
    this.runId,
    this.floor = 0,
    this.clearedToday = false,
  });
  final String code, name, description, stat, dailyTask, bossTask, minRank;
  final String? title;
  final int floors, floorXp, rewardXp, floor;
  final int? runId;
  final bool locked, clearedBefore, clearedToday;
  bool get active => runId != null;
  bool get bossNext => floor + 1 >= floors;

  factory Dungeon.fromJson(Map<String, dynamic> j) {
    final r = j['run'] as Map<String, dynamic>?;
    return Dungeon(
      code: j['code'] as String,
      name: j['name'] as String,
      description: j['description'] as String,
      stat: j['stat'] as String,
      floors: (j['floors'] as num).toInt(),
      dailyTask: j['daily_task'] as String,
      bossTask: j['boss_task'] as String,
      floorXp: (j['floor_xp'] as num).toInt(),
      rewardXp: (j['reward_xp'] as num).toInt(),
      title: j['title'] as String?,
      minRank: j['min_rank'] as String,
      locked: j['locked'] as bool,
      clearedBefore: j['cleared_before'] as bool,
      runId: (r?['id'] as num?)?.toInt(),
      floor: (r?['floor'] as num?)?.toInt() ?? 0,
      clearedToday: r?['cleared_today'] as bool? ?? false,
    );
  }
}

class Dungeons {
  const Dungeons({required this.list, this.recentFail});
  final List<Dungeon> list;
  final String? recentFail;
}

class DungeonsRepository {
  DungeonsRepository(this._db);
  final SupabaseClient _db;

  Future<Dungeons> dungeons() async {
    final j = await _db.rpc('my_dungeons') as Map<String, dynamic>;
    final f = j['recent_fail'] as Map<String, dynamic>?;
    return Dungeons(
      list: [for (final d in j['dungeons'] as List) Dungeon.fromJson(d as Map<String, dynamic>)],
      recentFail: f == null ? null : '${f['name']} (reached floor ${f['floor']})',
    );
  }

  Future<void> enter(String code) => _db.rpc('enter_dungeon', params: {'p_code': code});
  Future<void> leave(int run) => _db.rpc('leave_dungeon', params: {'p_run': run});

  Future<(AwardResult, bool)> clearFloor(int run) async {
    final j = await _db.rpc('clear_dungeon_floor', params: {'p_run': run}) as Map<String, dynamic>;
    return (AwardResult.fromJson(j['award'] as Map<String, dynamic>), j['cleared'] as bool);
  }
}

/// Dev previews may replace this (HS_DEV builds only).
DungeonsRepository? devDungeonsRepository;

final dungeonsRepositoryProvider =
    Provider<DungeonsRepository>((ref) => devDungeonsRepository ?? DungeonsRepository(ref.watch(supabaseProvider)));
final dungeonsProvider = FutureProvider<Dungeons>((ref) => ref.watch(dungeonsRepositoryProvider).dungeons());
