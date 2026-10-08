import 'package:postgres/postgres.dart';

import '../routines/routine_store.dart';

/// Persistência de treinos, sempre indexada pelo perfil da sessão.
///
/// Treinos excluídos (`deleted_at` preenchido) ficam invisíveis para todas as
/// consultas, exceto [restore].
abstract interface class WorkoutStore {
  /// Treinos ativos do perfil, mais recentes primeiro, com exercícios e séries
  /// na ordem registrada. [before] mantém só `performed_at` anterior a ele.
  Future<List<LastWorkout>> list(
    String profileId, {
    String? category,
    required int limit,
    DateTime? before,
  });

  /// Treino ativo do perfil; nulo se não existir, for de outro ou excluído.
  Future<LastWorkout?> find(String profileId, String workoutId);

  /// Grava a sessão e devolve seu id.
  Future<String> create(
    String profileId, {
    required String category,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  });

  /// Substitui, numa transação, os campos e todo o conteúdo do treino ativo e
  /// renova `updated_at`. Nulo se não existir, for de outro ou excluído.
  Future<LastWorkout?> update(
    String profileId,
    String workoutId, {
    required String category,
    required DateTime performedAt,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  });

  /// Exclusão lógica; falso se não existir, já excluído ou de outro perfil.
  /// Não altera `performed_at` nem `updated_at`.
  Future<bool> delete(String profileId, String workoutId);

  /// Desfaz a exclusão dentro de [restoreWindowSeconds]. Nulo se não existir,
  /// for de outro perfil, não estiver excluído ou a janela expirou.
  Future<LastWorkout?> restore(String profileId, String workoutId);
}

class PostgresWorkoutStore implements WorkoutStore {
  PostgresWorkoutStore(this._db);
  final Connection _db;

  static const _headColumns =
      'w.id::text, w.category, w.performed_at, w.duration_seconds, w.distance_meters::float8';

  @override
  Future<List<LastWorkout>> list(
    String profileId, {
    String? category,
    required int limit,
    DateTime? before,
  }) async {
    final heads = await _db.execute(
      Sql.named(
        'select $_headColumns from workout_sessions w where w.profile_id = @p and w.deleted_at is null and (@c::text is null or w.category = @c) and (@b::timestamptz is null or w.performed_at < @b) order by w.performed_at desc, w.created_at desc, w.id limit @l',
      ),
      parameters: {'p': profileId, 'c': category, 'b': before, 'l': limit},
    );
    return _withExercises(heads);
  }

  @override
  Future<LastWorkout?> find(String profileId, String workoutId) async {
    final heads = await _db.execute(
      Sql.named(
        'select $_headColumns from workout_sessions w where w.id = @id and w.profile_id = @p and w.deleted_at is null',
      ),
      parameters: {'id': workoutId, 'p': profileId},
    );
    return (await _withExercises(heads)).firstOrNull;
  }

  Future<List<LastWorkout>> _withExercises(List<List<Object?>> heads) async {
    if (heads.isEmpty) return const [];
    final rows = await _db.execute(
      Sql.named(
        'select e.workout_session_id::text, e.exercise_name, e.muscle_group, s.repetitions::int, s.load_kg::float8, e.id::text from workout_exercises e join workout_sets s on s.workout_exercise_id = e.id where e.workout_session_id = any(@ids::uuid[]) order by e.workout_session_id, e.position, s.set_number',
      ),
      parameters: {
        'ids': [for (final h in heads) h[0] as String],
      },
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
    await _insertExercises(tx, id, exercises);
    return id;
  });

  @override
  Future<LastWorkout?> update(
    String profileId,
    String workoutId, {
    required String category,
    required DateTime performedAt,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  }) async {
    final updated = await _db.runTx((tx) async {
      final rows = await tx.execute(
        Sql.named(
          'update workout_sessions set category = @category, performed_at = @performed, duration_seconds = @duration, distance_meters = @distance, updated_at = now() where id = @id and profile_id = @p and deleted_at is null returning id',
        ),
        parameters: {
          'id': workoutId,
          'p': profileId,
          'category': category,
          'performed': performedAt,
          'duration': durationSeconds,
          'distance': distanceMeters,
        },
      );
      if (rows.isEmpty) return false;
      // As séries saem em cascata e (sessão, posição) fica livre.
      await tx.execute(
        Sql.named(
          'delete from workout_exercises where workout_session_id = @id',
        ),
        parameters: {'id': workoutId},
      );
      await _insertExercises(tx, workoutId, exercises);
      return true;
    });
    return updated ? find(profileId, workoutId) : null;
  }

  @override
  Future<bool> delete(String profileId, String workoutId) async {
    final rows = await _db.execute(
      Sql.named(
        'update workout_sessions set deleted_at = now() where id = @id and profile_id = @p and deleted_at is null returning 1',
      ),
      parameters: {'id': workoutId, 'p': profileId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<LastWorkout?> restore(String profileId, String workoutId) async {
    final rows = await _db.execute(
      Sql.named(
        'update workout_sessions set deleted_at = null where id = @id and profile_id = @p and deleted_at > now() - make_interval(secs => @w) returning 1',
      ),
      parameters: {'id': workoutId, 'p': profileId, 'w': restoreWindowSeconds},
    );
    return rows.isEmpty ? null : find(profileId, workoutId);
  }

  Future<void> _insertExercises(
    TxSession tx,
    String sessionId,
    List<RoutineExercise> exercises,
  ) async {
    for (var i = 0; i < exercises.length; i++) {
      final e = exercises[i];
      final exercise = await tx.execute(
        Sql.named(
          'insert into workout_exercises (workout_session_id, position, exercise_name, muscle_group) values (@session, @pos, @name, @group) returning id',
        ),
        parameters: {
          'session': sessionId,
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
  }
}
