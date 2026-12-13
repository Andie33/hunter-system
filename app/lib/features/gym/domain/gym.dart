// Gym (STR) models. Shapes match the server's my_gym() and the reference tables.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;
double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

class Exercise {
  const Exercise({
    required this.code,
    required this.name,
    required this.muscle,
    required this.secondary,
    required this.equipment,
    required this.bodyweight,
  });
  final String code, name, muscle, equipment;
  final List<String> secondary;
  final bool bodyweight;

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
        code: j['code'] as String,
        name: j['name'] as String,
        muscle: j['primary_muscle'] as String,
        secondary: [for (final s in j['secondary'] as List) s as String],
        equipment: j['equipment'] as String,
        bodyweight: j['is_bodyweight'] as bool,
      );
}

class PlannedExercise {
  const PlannedExercise({required this.exercise, required this.sets, required this.repsLow, required this.repsHigh});
  final String exercise;
  final int sets, repsLow, repsHigh;
}

class ProgramDay {
  const ProgramDay({required this.index, required this.name, required this.exercises});
  final int index;
  final String name;
  final List<PlannedExercise> exercises;
}

class Program {
  const Program({required this.code, required this.name, required this.description, required this.daysPerWeek, required this.days});
  final String code, name, description;
  final int daysPerWeek;
  final List<ProgramDay> days;

  factory Program.fromJson(Map<String, dynamic> j) {
    final days = [
      for (final d in j['program_days'] as List)
        ProgramDay(
          index: _i(d['day_index']),
          name: d['name'] as String,
          exercises: [
            for (final e in (d['program_exercises'] as List)..sort((a, b) => _i(a['sort_order']).compareTo(_i(b['sort_order']))))
              PlannedExercise(
                exercise: e['exercise_code'] as String,
                sets: _i(e['sets']),
                repsLow: _i(e['reps_low']),
                repsHigh: _i(e['reps_high']),
              ),
          ],
        ),
    ]..sort((a, b) => a.index.compareTo(b.index));
    return Program(
      code: j['code'] as String,
      name: j['name'] as String,
      description: j['description'] as String,
      daysPerWeek: _i(j['days_per_week']),
      days: days,
    );
  }
}

class MuscleRank {
  const MuscleRank({required this.code, required this.name, required this.rank, required this.score, this.lastTrained, required this.sets28d});
  final String code, name, rank;
  final double score;
  final String? lastTrained;
  final int sets28d;
}

class RecentWorkout {
  const RecentWorkout({required this.day, required this.title, required this.sets, required this.volume, required this.minutes});
  final String day, title;
  final int sets, minutes;
  final double volume;
}

class Gym {
  const Gym({
    required this.muscles,
    this.bodyWeight,
    this.programCode,
    this.programName,
    this.nextDayIndex = 0,
    this.nextDayName,
    required this.recent,
    required this.weekSets,
    required this.workoutsToday,
  });
  final List<MuscleRank> muscles;
  final double? bodyWeight;
  final String? programCode, programName, nextDayName;
  final int nextDayIndex, weekSets, workoutsToday;
  final List<RecentWorkout> recent;

  factory Gym.fromJson(Map<String, dynamic> j) {
    final p = j['program'] as Map<String, dynamic>?;
    return Gym(
      muscles: [
        for (final m in j['muscles'] as List)
          MuscleRank(
            code: m['code'] as String,
            name: m['name'] as String,
            rank: m['rank'] as String,
            score: _d(m['score']),
            lastTrained: m['last_trained'] as String?,
            sets28d: _i(m['sets_28d']),
          ),
      ],
      bodyWeight: (j['body_weight'] as num?)?.toDouble(),
      programCode: p?['code'] as String?,
      programName: p?['name'] as String?,
      nextDayIndex: _i(p?['next_day_index']),
      nextDayName: p?['next_day_name'] as String?,
      recent: [
        for (final w in j['recent'] as List)
          RecentWorkout(
            day: w['day'] as String,
            title: w['title'] as String,
            sets: _i(w['sets']),
            volume: _d(w['volume']),
            minutes: _i(w['minutes']),
          ),
      ],
      weekSets: _i(j['week_sets']),
      workoutsToday: _i(j['workouts_today']),
    );
  }
}

/// One set being logged in the workout screen.
class LoggedSet {
  LoggedSet({required this.reps, required this.weight});
  int reps;
  double weight;
  bool done = false;
}
