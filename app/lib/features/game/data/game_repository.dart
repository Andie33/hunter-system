import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/models.dart';

class GameRepository {
  GameRepository(this._db);
  final SupabaseClient _db;

  Future<Dashboard> dashboard() async {
    final j = await _db.rpc('my_dashboard');
    return Dashboard.fromJson(j as Map<String, dynamic>);
  }

  Future<AwardResult> completeTutorial(String code) async {
    final j = await _db.rpc('complete_tutorial', params: {'p_code': code});
    return AwardResult.fromJson(j as Map<String, dynamic>);
  }

  Future<AwakeningResult> completeAwakening({
    required Map<String, int> answers,
    required String mainGoal,
    required bool deenEnabled,
  }) async {
    final j = await _db.rpc('complete_awakening', params: {
      'p_answers': answers,
      'p_main_goal': mainGoal,
      'p_deen_enabled': deenEnabled,
    });
    return AwakeningResult.fromJson(j as Map<String, dynamic>);
  }

  Future<Map<String, String>> classNames() async {
    final rows = await _db.from('classes').select('code, name');
    return {for (final r in rows) r['code'] as String: r['name'] as String};
  }

  Future<void> saveFeedbackSettings({required bool sound, required bool haptics}) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    await _db.from('user_settings').upsert({'user_id': uid, 'sfx_on': sound, 'haptics_on': haptics});
  }
}

final gameRepositoryProvider = Provider((ref) => GameRepository(ref.watch(supabaseProvider)));

final dashboardProvider = FutureProvider<Dashboard>((ref) => ref.watch(gameRepositoryProvider).dashboard());
