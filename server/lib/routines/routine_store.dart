import 'package:postgres/postgres.dart';

class RoutineSet {
  const RoutineSet({required this.repetitions, required this.loadKg});

  final int repetitions;
  final double loadKg;

  Map<String, Object?> toJson() => {
    'repetitions': repetitions,
    'loadKg': loadKg,
  };
}

class RoutineExercise {
  const RoutineExercise({
    required this.name,
    required this.muscleGroup,
    required this.sets,
  });

  final String name;
  final String muscleGroup;
  final List<RoutineSet> sets;

  Map<String, Object?> toJson() => {
    'name': name,
    'muscleGroup': muscleGroup,
    'sets': [for (final s in sets) s.toJson()],
  };
}

class Routine {
  const Routine({
    required this.id,
    required this.name,
    required this.category,
    required this.exercises,
    required this.createdAt,
    required this.updatedAt,
    this.weekdays = const [],
  });

  final String id;
  final String name;
  final String category;

  /// Dias agendados: 1 = segunda ... 7 = domingo, ordenados e sem repetição.
  final List<int> weekdays;
  final List<RoutineExercise> exercises;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'weekdays': weekdays,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'exercises': [for (final e in exercises) e.toJson()],
  };
}

/// Treino já realizado: chaves de `GET /workouts` mais a lista de exercícios.
class LastWorkout {
  const LastWorkout({
    required this.id,
    required this.category,
    required this.performedAt,
    required this.durationSeconds,
    required this.exercises,
    this.distanceMeters,
  });

  final double? distanceMeters;
  final String id;
  final String category;
  final DateTime performedAt;
  final int durationSeconds;
  final List<RoutineExercise> exercises;

  Map<String, Object?> toJson() => {
    'id': id,
    'category': category,
    'performed_at': performedAt.toUtc().toIso8601String(),
    'duration_seconds': durationSeconds,
    'distance_meters': distanceMeters,
    'exercises': [for (final e in exercises) e.toJson()],
  };
}

/// O perfil já tem rotina ativa com o mesmo nome.
class RoutineNameTaken implements Exception {
  const RoutineNameTaken();
}

/// O perfil já tem [maxRoutinesPerProfile] rotinas ativas.
class RoutineLimitReached implements Exception {
  const RoutineLimitReached();
}

const maxRoutinesPerProfile = 50;
const maxSetsPerExercise = 30;

/// Janela, em segundos, em que uma exclusão lógica ainda pode ser desfeita.
const restoreWindowSeconds = 60;

/// Persistência de rotinas, sempre indexada pelo perfil da sessão.
abstract interface class RoutineStore {
  Future<List<Routine>> list(String profileId);

  /// Lança [RoutineNameTaken] se o nome já existe entre as rotinas ativas e
  /// [RoutineLimitReached] no limite de rotinas por perfil.
  Future<Routine> create(
    String profileId,
    String name,
    List<RoutineExercise> exercises, {
    List<int> weekdays = const [],
  });

  /// Rotinas ativas agendadas para [weekday] (1 = segunda ... 7 = domingo).
  Future<List<Routine>> today(String profileId, int weekday);

  /// Exercícios de um treino de musculação do perfil; nulo se não existir ou
  /// for de outro perfil.
  Future<List<RoutineExercise>?> workoutExercises(
    String profileId,
    String sessionId,
  );

  /// Atualiza nome e/ou dias da semana (substitui o conjunto) de uma rotina
  /// ativa do perfil; nulo se não existir ou for de outro. Lança
  /// [RoutineNameTaken] se o nome já é de outra rotina ativa.
  Future<Routine?> update(
    String profileId,
    String routineId, {
    String? name,
    List<int>? weekdays,
  });

  /// Desfaz a exclusão lógica dentro de [restoreWindowSeconds]. Nulo se não
  /// existir, for de outro perfil, não estiver excluída ou a janela expirou.
  /// Lança [RoutineNameTaken] se o nome foi reutilizado e
  /// [RoutineLimitReached] se o perfil já está no limite.
  Future<Routine?> restore(String profileId, String routineId);

  /// Exclusão lógica; falso se não existir, já excluída ou de outro perfil.
  Future<bool> delete(String profileId, String routineId);

  Future<LastWorkout?> lastWorkout(String profileId, String category);
}

const _headColumns =
    'id::text, name, category, created_at, updated_at, weekdays::int[]';

class PostgresRoutineStore implements RoutineStore {
  PostgresRoutineStore(this._db);
  final Connection _db;

  @override
  Future<List<Routine>> list(String profileId) async {
    final heads = await _db.execute(
      Sql.named(
        'select $_headColumns from routines where profile_id = @p and deleted_at is null order by updated_at desc, id',
      ),
      parameters: {'p': profileId},
    );
    return [for (final h in heads) await _routine(h)];
  }

  @override
  Future<List<Routine>> today(String profileId, int weekday) async {
    final heads = await _db.execute(
      Sql.named(
        'select $_headColumns from routines where profile_id = @p and deleted_at is null and @d:int2 = any(weekdays) order by updated_at desc, id',
      ),
      parameters: {'p': profileId, 'd': weekday},
    );
    return [for (final h in heads) await _routine(h)];
  }

  Future<Routine> _routine(List<Object?> h) async => Routine(
    id: h[0] as String,
    name: h[1] as String,
    category: h[2] as String,
    createdAt: h[3] as DateTime,
    updatedAt: h[4] as DateTime,
    weekdays: [for (final d in h[5] as List) (d as num).toInt()],
    exercises: await _exercises(
      'select e.id::text, e.exercise_name, e.muscle_group from routine_exercises e where e.routine_id = @id order by e.position',
      'select s.repetitions::int, s.load_kg::float8 from routine_sets s where s.routine_exercise_id = @id order by s.set_number',
      h[0] as String,
    ),
  );

  Future<List<RoutineExercise>> _exercises(
    String exercisesSql,
    String setsSql,
    String parentId,
  ) async {
    final rows = await _db.execute(
      Sql.named(exercisesSql),
      parameters: {'id': parentId},
    );
    final list = <RoutineExercise>[];
    for (final r in rows) {
      final sets = await _db.execute(
        Sql.named(setsSql),
        parameters: {'id': r[0]},
      );
      list.add(
        RoutineExercise(
          name: r[1] as String,
          muscleGroup: r[2] as String,
          sets: [
            for (final s in sets)
              RoutineSet(
                repetitions: (s[0] as num).toInt(),
                loadKg: (s[1] as num).toDouble(),
              ),
          ],
        ),
      );
    }
    return list;
  }

  @override
  Future<Routine> create(
    String profileId,
    String name,
    List<RoutineExercise> exercises, {
    List<int> weekdays = const [],
  }) async {
    try {
      final head = await _db.runTx((tx) async {
        final active = await tx.execute(
          Sql.named(
            'select count(*)::int from routines where profile_id = @p and deleted_at is null',
          ),
          parameters: {'p': profileId},
        );
        if ((active.first[0] as int) >= maxRoutinesPerProfile) {
          throw const RoutineLimitReached();
        }
        final inserted = await tx.execute(
          Sql.named(
            "insert into routines (profile_id, name, category, weekdays) values (@p, @n, 'strength', @w:_int2) returning id::text, created_at, updated_at",
          ),
          parameters: {'p': profileId, 'n': name, 'w': _sorted(weekdays)},
        );
        final id = inserted.first[0];
        for (var i = 0; i < exercises.length; i++) {
          final e = exercises[i];
          final ex = await tx.execute(
            Sql.named(
              'insert into routine_exercises (routine_id, position, exercise_name, muscle_group) values (@r, @pos, @n, @g) returning id',
            ),
            parameters: {
              'r': id,
              'pos': i + 1,
              'n': e.name,
              'g': e.muscleGroup,
            },
          );
          for (var j = 0; j < e.sets.length; j++) {
            await tx.execute(
              Sql.named(
                'insert into routine_sets (routine_exercise_id, set_number, repetitions, load_kg) values (@e, @n, @rep, @l)',
              ),
              parameters: {
                'e': ex.first[0],
                'n': j + 1,
                'rep': e.sets[j].repetitions,
                'l': e.sets[j].loadKg,
              },
            );
          }
        }
        return inserted.first;
      });
      return Routine(
        id: head[0] as String,
        name: name,
        category: 'strength',
        createdAt: head[1] as DateTime,
        updatedAt: head[2] as DateTime,
        weekdays: _sorted(weekdays),
        exercises: exercises,
      );
    } on ServerException catch (e) {
      if (e.code == '23505') throw const RoutineNameTaken();
      rethrow;
    }
  }

  @override
  Future<List<RoutineExercise>?> workoutExercises(
    String profileId,
    String sessionId,
  ) async {
    final owned = await _db.execute(
      Sql.named(
        "select 1 from workout_sessions where id = @s and profile_id = @p and category = 'strength' and deleted_at is null",
      ),
      parameters: {'s': sessionId, 'p': profileId},
    );
    return owned.isEmpty ? null : _sessionExercises(sessionId);
  }

  Future<List<RoutineExercise>> _sessionExercises(
    String sessionId,
  ) => _exercises(
    'select e.id::text, e.exercise_name, e.muscle_group from workout_exercises e where e.workout_session_id = @id order by e.position',
    'select s.repetitions::int, s.load_kg::float8 from workout_sets s where s.workout_exercise_id = @id order by s.set_number',
    sessionId,
  );

  @override
  Future<Routine?> update(
    String profileId,
    String routineId, {
    String? name,
    List<int>? weekdays,
  }) async {
    try {
      final rows = await _db.execute(
        Sql.named(
          'update routines set name = coalesce(@n, name), weekdays = coalesce(@w:_int2, weekdays), updated_at = now() where id = @r and profile_id = @p and deleted_at is null returning $_headColumns',
        ),
        parameters: {
          'r': routineId,
          'p': profileId,
          'n': name,
          'w': weekdays == null ? null : _sorted(weekdays),
        },
      );
      return rows.isEmpty ? null : await _routine(rows.first);
    } on ServerException catch (e) {
      if (e.code == '23505') throw const RoutineNameTaken();
      rethrow;
    }
  }

  @override
  Future<Routine?> restore(String profileId, String routineId) async {
    try {
      final rows = await _db.runTx((tx) async {
        final active = await tx.execute(
          Sql.named(
            'select count(*)::int from routines where profile_id = @p and deleted_at is null',
          ),
          parameters: {'p': profileId},
        );
        final restored = await tx.execute(
          Sql.named(
            "update routines set deleted_at = null where id = @r and profile_id = @p and deleted_at > now() - make_interval(secs => @w) returning $_headColumns",
          ),
          parameters: {
            'r': routineId,
            'p': profileId,
            'w': restoreWindowSeconds,
          },
        );
        if (restored.isNotEmpty &&
            (active.first[0] as int) >= maxRoutinesPerProfile) {
          throw const RoutineLimitReached();
        }
        return restored;
      });
      return rows.isEmpty ? null : await _routine(rows.first);
    } on ServerException catch (e) {
      if (e.code == '23505') throw const RoutineNameTaken();
      rethrow;
    }
  }

  @override
  Future<bool> delete(String profileId, String routineId) async {
    final rows = await _db.execute(
      Sql.named(
        'update routines set deleted_at = now() where id = @r and profile_id = @p and deleted_at is null returning 1',
      ),
      parameters: {'r': routineId, 'p': profileId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<LastWorkout?> lastWorkout(String profileId, String category) async {
    final head = await _db.execute(
      Sql.named(
        'select id::text, category, performed_at, duration_seconds, distance_meters::float8 from workout_sessions where profile_id = @p and category = @c and deleted_at is null order by performed_at desc, created_at desc limit 1',
      ),
      parameters: {'p': profileId, 'c': category},
    );
    if (head.isEmpty) return null;
    final h = head.first;
    return LastWorkout(
      id: h[0] as String,
      category: h[1] as String,
      performedAt: h[2] as DateTime,
      durationSeconds: (h[3] as num).toInt(),
      distanceMeters: (h[4] as num?)?.toDouble(),
      exercises: await _sessionExercises(h[0] as String),
    );
  }
}

List<int> _sorted(List<int> days) => ([...days]..sort());
