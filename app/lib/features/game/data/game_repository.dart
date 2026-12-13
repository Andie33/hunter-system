import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/models.dart';
import '../domain/today.dart';
import '../../rewards/data/rewards_repository.dart';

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

  // ---- M3: daily loop
  Future<Today> today() async => Today.fromJson(await _db.rpc('my_today') as Map<String, dynamic>);

  Future<AwardResult> completeQuest(int id) async =>
      AwardResult.fromJson(await _db.rpc('complete_quest', params: {'p_id': id}) as Map<String, dynamic>);

  Future<FocusSession> startFocus(int minutes, String? label) async => FocusSession.fromJson(
      await _db.rpc('start_focus', params: {'p_minutes': minutes, 'p_label': label}) as Map<String, dynamic>);

  Future<List<AwardResult>> finishFocus(int id) async =>
      AwardResult.listFrom(await _db.rpc('finish_focus', params: {'p_id': id}) as Map<String, dynamic>);

  Future<void> abandonFocus(int id) => _db.rpc('abandon_focus', params: {'p_id': id});

  Future<List<AwardResult>> logReading(int pages, String? book) async => AwardResult.listFrom(
      await _db.rpc('log_reading', params: {'p_pages': pages, 'p_book': book}) as Map<String, dynamic>);

  Future<List<AwardResult>> checkInWake() async =>
      AwardResult.listFrom(await _db.rpc('check_in_wake') as Map<String, dynamic>);

  Future<void> addHabit(String name) => _db.rpc('add_quit_habit', params: {'p_name': name});

  Future<AwardResult> claimHabit(int id) async =>
      AwardResult.fromJson(await _db.rpc('claim_quit_day', params: {'p_id': id}) as Map<String, dynamic>);

  Future<void> resetHabit(int id) => _db.rpc('reset_quit_habit', params: {'p_id': id});
  Future<void> archiveHabit(int id) => _db.rpc('archive_quit_habit', params: {'p_id': id});
  Future<void> takeRestDay() => _db.rpc('take_rest_day');
  Future<void> setBusyMode(int days) => _db.rpc('set_busy_mode', params: {'p_days': days});
  Future<void> setFocusStats(List<String> stats) => _db.rpc('set_focus_stats', params: {'p_stats': stats});

  Future<void> setWakeTime(String hhmm) async {
    final uid = _db.auth.currentUser!.id;
    await _db.from('user_settings').update({'wake_time': hhmm, 'updated_at': DateTime.now().toIso8601String()}).eq('user_id', uid);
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

/// Dev previews only (HS_DEV builds): a fake repository to use instead of the server.
GameRepository? devGameRepository;

final gameRepositoryProvider =
    Provider<GameRepository>((ref) => devGameRepository ?? GameRepository(ref.watch(supabaseProvider)));

final dashboardProvider = FutureProvider<Dashboard>((ref) => ref.watch(gameRepositoryProvider).dashboard());

final todayProvider = FutureProvider<Today>((ref) => ref.watch(gameRepositoryProvider).today());

/// Refresh everything shown on the home screen after an action.
void refreshGame(WidgetRef ref) {
  ref.invalidate(dashboardProvider);
  ref.invalidate(todayProvider);
  ref.invalidate(rewardsProvider); // a cleared day may have earned a chest
}
