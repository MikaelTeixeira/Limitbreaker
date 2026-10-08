import 'package:postgres/postgres.dart';

import '../routines/routine_store.dart';

/// Persistência de treinos, sempre indexada pelo perfil da sessão.
abstract interface class WorkoutStore {
  /// Treinos do perfil, mais recentes primeiro, com exercícios e séries na
  /// ordem registrada.
  Future<List<LastWorkout>> list(String profileId);

  /// Grava a sessão e devolve seu id.
  Future<String> create(
    String profileId, {
    required String category,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  });
}

class PostgresWorkoutStore implements WorkoutStore {
  PostgresWorkoutStore(this._db);
  final Connection _db;

  @override
  Future<List<LastWorkout>> list(String profileId) async {
    final heads = await _db.execute(
      Sql.named(
        'select id::text, category, performed_at, duration_seconds, distance_meters::float8 from workout_sessions where profile_id = @p order by performed_at desc, created_at desc',
      ),
      parameters: {'p': profileId},
    );
    final rows = await _db.execute(
      Sql.named(
        'select e.workout_session_id::text, e.exercise_name, e.muscle_group, s.repetitions::int, s.load_kg::float8, e.id::text from workout_exercises e join workout_sets s on s.workout_exercise_id = e.id join workout_sessions w on w.id = e.workout_session_id where w.profile_id = @p order by e.workout_session_id, e.position, s.set_number',
      ),
      parameters: {'p': profileId},
    );
    // Linhas já vêm por sessão, posição do exercício e número da série.
    final bySession = <String, List<RoutineExercise>>{};
    String? currentExercise;
    for (final r in rows) {
      final exerciseId = r[5] as String;
      if (exerciseId != currentExercise) {
        currentExercise = exerciseId;
        bySession
            .putIfAbsent(r[0] as String, () => [])
            .add(
              RoutineExercise(
                name: r[1] as String,
                muscleGroup: r[2] as String,
                sets: <RoutineSet>[],
              ),
            );
      }
      bySession[r[0] as String]!.last.sets.add(
        RoutineSet(
          repetitions: (r[3] as num).toInt(),
          loadKg: (r[4] as num).toDouble(),
        ),
      );
    }
    return [
      for (final h in heads)
        LastWorkout(
          id: h[0] as String,
          category: h[1] as String,
          performedAt: h[2] as DateTime,
          durationSeconds: (h[3] as num).toInt(),
          distanceMeters: (h[4] as num?)?.toDouble(),
          exercises: bySession[h[0]] ?? const [],
        ),
    ];
  }

  @override
  Future<String> create(
    String profileId, {
    required String category,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  }) => _db.runTx((tx) async {
    final inserted = await tx.execute(
      Sql.named(
        'insert into workout_sessions (profile_id, category, performed_at, duration_seconds, distance_meters) values (@profile, @category, now(), @duration, @distance) returning id::text',
      ),
      parameters: {
        'profile': profileId,
        'category': category,
        'duration': durationSeconds,
        'distance': distanceMeters,
      },
    );
    final id = inserted.first[0] as String;
    for (var i = 0; i < exercises.length; i++) {
      final e = exercises[i];
      final exercise = await tx.execute(
        Sql.named(
          'insert into workout_exercises (workout_session_id, position, exercise_name, muscle_group) values (@session, @pos, @name, @group) returning id',
        ),
        parameters: {
          'session': id,
          'pos': i + 1,
          'name': e.name,
          'group': e.muscleGroup,
        },
      );
      for (var j = 0; j < e.sets.length; j++) {
        await tx.execute(
          Sql.named(
            'insert into workout_sets (workout_exercise_id, set_number, repetitions, load_kg) values (@exercise, @number, @reps, @load)',
          ),
          parameters: {
            'exercise': exercise.first[0],
            'number': j + 1,
            'reps': e.sets[j].repetitions,
            'load': e.sets[j].loadKg,
          },
        );
      }
    }
    return id;
  });
}
