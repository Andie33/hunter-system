import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';
import '../domain/gym.dart';

class WorkoutResult {
  const WorkoutResult({required this.awards, required this.prs});
  final List<AwardResult> awards;
  final List<String> prs;
}

class GymRepository {
  GymRepository(this._db);
  final SupabaseClient _db;

  Future<Gym> gym() async => Gym.fromJson(await _db.rpc('my_gym') as Map<String, dynamic>);

  Future<List<Exercise>> exercises() async {
    final rows = await _db.from('exercises').select().order('sort_order');
    return [for (final r in rows) Exercise.fromJson(r)];
  }

  Future<List<Program>> programs() async {
    final rows = await _db
        .from('programs')
        .select('code, name, description, days_per_week, program_days(day_index, name, program_exercises(sort_order, exercise_code, sets, reps_low, reps_high))')
        .order('sort_order');
    return [for (final r in rows) Program.fromJson(r)];
  }

  Future<void> chooseProgram(String? code) => _db.rpc('choose_program', params: {'p_code': code});

  Future<void> setBodyWeight(double kg) => _db.rpc('set_body_weight', params: {'p_kg': kg});

  /// Sets from the last session of this exercise: [(reps, weight)].
  Future<List<(int, double)>> lastSets(String code) async {
    final j = await _db.rpc('exercise_last', params: {'p_code': code}) as List;
    return [for (final s in j) ((s['reps'] as num).toInt(), (s['weight'] as num).toDouble())];
  }

  Future<WorkoutResult> logWorkout({
    required List<({String exercise, int reps, double weight})> sets,
    required int minutes,
    String? programCode,
    int? dayIndex,
    String? title,
  }) async {
    final j = await _db.rpc('log_workout', params: {
      'p_sets': [for (final s in sets) {'exercise': s.exercise, 'reps': s.reps, 'weight': s.weight}],
      'p_duration_min': minutes,
      'p_program_code': programCode,
      'p_day_index': dayIndex,
      'p_title': title,
    }) as Map<String, dynamic>;
    return WorkoutResult(
      awards: AwardResult.listFrom(j),
      prs: [for (final p in j['prs'] as List) '${p['exercise']}'],
    );
  }
}

/// Dev previews may replace this (HS_DEV builds only).
GymRepository? devGymRepository;

final gymRepositoryProvider = Provider<GymRepository>((ref) => devGymRepository ?? GymRepository(ref.watch(supabaseProvider)));
final gymProvider = FutureProvider<Gym>((ref) => ref.watch(gymRepositoryProvider).gym());
final exercisesProvider = FutureProvider<List<Exercise>>((ref) => ref.watch(gymRepositoryProvider).exercises());
final programsProvider = FutureProvider<List<Program>>((ref) => ref.watch(gymRepositoryProvider).programs());

const muscleNames = {
  'chest': 'Chest', 'back': 'Back', 'shoulders': 'Shoulders', 'arms': 'Arms', 'core': 'Core',
  'quads': 'Quads', 'hamstrings': 'Hamstrings & Glutes', 'calves': 'Calves',
};
