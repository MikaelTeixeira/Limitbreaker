import 'dart:convert';

import 'package:limit_breaker_local_api/http/workout_routes.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
import 'package:limit_breaker_local_api/workouts/workout_store.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

class _Row {
  _Row(this.profile, this.workout);
  final String profile;
  LastWorkout workout;
  DateTime? deletedAt;
}

class _MemoryStore implements WorkoutStore {
  final rows = <_Row>[];
  DateTime now = DateTime.utc(2026, 8, 17, 12);

  Iterable<LastWorkout> get saved => rows.map((r) => r.workout);

  _Row? _row(String profile, String id) =>
      rows.where((r) => r.profile == profile && r.workout.id == id).firstOrNull;

  @override
  Future<List<LastWorkout>> list(
    String profileId, {
    String? category,
    required int limit,
    DateTime? before,
  }) async {
    final items = [
      for (final r in rows)
        if (r.profile == profileId &&
            r.deletedAt == null &&
            (category == null || r.workout.category == category) &&
            (before == null || r.workout.performedAt.isBefore(before)))
          r.workout,
    ]..sort((a, b) => b.performedAt.compareTo(a.performedAt));
    return items.take(limit).toList();
  }

  @override
  Future<LastWorkout?> find(String profileId, String workoutId) async {
    final r = _row(profileId, workoutId);
    return r == null || r.deletedAt != null ? null : r.workout;
  }

  @override
  Future<String> create(
    String profileId, {
    required String category,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  }) async {
    final n = rows.length.toString().padLeft(12, '0');
    final id = '00000000-0000-0000-0000-$n';
    rows.add(
      _Row(
        profileId,
        LastWorkout(
          id: id,
          category: category,
          performedAt: DateTime.utc(
            2026,
            8,
            17,
          ).add(Duration(hours: rows.length)),
          durationSeconds: durationSeconds,
          distanceMeters: distanceMeters,
          exercises: exercises,
        ),
      ),
    );
    return id;
  }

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
    final r = _row(profileId, workoutId);
    if (r == null || r.deletedAt != null) return null;
    return r.workout = LastWorkout(
      id: workoutId,
      category: category,
      performedAt: performedAt,
      durationSeconds: durationSeconds,
      distanceMeters: distanceMeters,
      exercises: exercises,
    );
  }

  @override
  Future<bool> delete(String profileId, String workoutId) async {
    final r = _row(profileId, workoutId);
    if (r == null || r.deletedAt != null) return false;
    r.deletedAt = now;
    return true;
  }

  @override
  Future<LastWorkout?> restore(String profileId, String workoutId) async {
    final r = _row(profileId, workoutId);
    final at = r?.deletedAt;
    if (r == null || at == null) return null;
    if (now.difference(at).inSeconds > restoreWindowSeconds) return null;
    r.deletedAt = null;
    return r.workout;
  }
}

void main() {
  late _MemoryStore store;
  late Handler handler;

  setUp(() {
    store = _MemoryStore();
    final routes = WorkoutRoutes(
      resolveProfile: (r) async => switch (r.headers['authorization']) {
        'Bearer token-a' => 'profile-a',
        'Bearer token-b' => 'profile-b',
        _ => null,
      },
      store: store,
    );
    handler =
        (Router()
              ..get('/workouts', routes.list)
              ..post('/workouts', routes.create)
              ..patch('/workouts/<id>', routes.update)
              ..delete('/workouts/<id>', routes.delete)
              ..post('/workouts/<id>/restore', routes.restore))
            .call;
  });

  Future<Response> call(
    String method, {
    String? token,
    Object? body,
    String path = '/workouts',
  }) async => handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {if (token != null) 'authorization': 'Bearer $token'},
      body: body == null ? null : jsonEncode(body),
    ),
  );

  test('sem token responde 401', () async {
    expect((await call('GET')).statusCode, 401);
    expect((await call('POST', body: {})).statusCode, 401);
    expect(store.saved, isEmpty);
  });

  test('contrato antigo (séries uniformes) continua aceito', () async {
    final r = await call(
      'POST',
      token: 'token-a',
      body: {
        'category': 'strength',
        'durationSeconds': 1800,
        'exercises': [
          {
            'name': 'Supino',
            'muscleGroup': 'Peito',
            'sets': 3,
            'repetitions': 10,
            'loadKg': 40,
          },
        ],
      },
    );
    expect(r.statusCode, 201);
    final sets = store.saved.single.exercises.single.sets;
    expect(sets.map((s) => (s.repetitions, s.loadKg)), [
      (10, 40.0),
      (10, 40.0),
      (10, 40.0),
    ]);
  });

  test('aceita séries explícitas, uma por série, na ordem enviada', () async {
    final r = await call(
      'POST',
      token: 'token-a',
      body: {
        'category': 'strength',
        'exercises': [
          {
            'name': 'Agachamento',
            'muscleGroup': 'Pernas',
            'sets': [
              {'repetitions': 12, 'loadKg': 50},
              {'repetitions': 8, 'loadKg': 62.5},
            ],
          },
          {
            'name': 'Supino',
            'muscleGroup': 'Peito',
            'sets': 2,
            'repetitions': 5,
            'loadKg': 80,
          },
        ],
      },
    );
    expect(r.statusCode, 201);
    final list = jsonDecode(
      await (await call('GET', token: 'token-a')).readAsString(),
    );
    final ex = list['items'][0]['exercises'] as List;
    expect(ex.map((e) => e['name']), ['Agachamento', 'Supino']);
    expect(ex[0]['sets'], [
      {'repetitions': 12, 'loadKg': 50.0},
      {'repetitions': 8, 'loadKg': 62.5},
    ]);
    // Outro usuário não vê.
    final other = jsonDecode(
      await (await call('GET', token: 'token-b')).readAsString(),
    );
    expect(other['items'], isEmpty);
  });

  test('validações: 400 com error, code e fields', () async {
    for (final body in <Object?>[
      {'category': 'strength'},
      {'category': 'running'},
      {'category': 'yoga', 'exercises': []},
      {
        'category': 'strength',
        'exercises': [
          {
            'name': 'x',
            'muscleGroup': 'Peito',
            'sets': [
              {'repetitions': 0, 'loadKg': 5},
            ],
          },
        ],
      },
      {
        'category': 'strength',
        'exercises': [
          {
            'name': 'Supino',
            'muscleGroup': 'Peito',
            'sets': [
              for (var i = 0; i < maxSetsPerWorkoutExercise + 1; i++)
                {'repetitions': 5, 'loadKg': 5},
            ],
          },
        ],
      },
    ]) {
      final r = await call('POST', token: 'token-a', body: body);
      expect(r.statusCode, 400, reason: '$body');
      final json = jsonDecode(await r.readAsString());
      expect(json['error'], 'Dados do treino inválidos.');
      expect(json['code'], 'validation_failed');
    }
    expect(store.saved, isEmpty);
  });

  group('histórico: editar, excluir, restaurar', () {
    late String id;
    Map<String, dynamic> strength() => {
      'category': 'strength',
      'durationSeconds': 1200,
      'exercises': [
        {
          'name': 'Supino',
          'muscleGroup': 'Peito',
          'sets': [
            {'repetitions': 10, 'loadKg': 40},
            {'repetitions': 8, 'loadKg': 45},
          ],
        },
        {
          'name': 'Remada',
          'muscleGroup': 'Costas',
          'sets': [
            {'repetitions': 12, 'loadKg': 30},
          ],
        },
      ],
    };
    Future<Map> json(Response r) async => jsonDecode(await r.readAsString());
    Future<int> status(
      String method,
      String path, {
      String token = 'token-a',
      Object? body,
    }) async =>
        (await call(method, token: token, path: path, body: body)).statusCode;

    setUp(() async {
      id =
          (await json(
                await call('POST', token: 'token-a', body: strength()),
              ))['id']
              as String;
    });

    test('sem token = 401 em PATCH, DELETE e restore', () async {
      final patch = await call(
        'PATCH',
        path: '/workouts/$id',
        body: {'durationSeconds': 5},
      );
      expect(patch.statusCode, 401);
      expect((await call('DELETE', path: '/workouts/$id')).statusCode, 401);
      expect(
        (await call('POST', path: '/workouts/$id/restore')).statusCode,
        401,
      );
      expect(store.saved.single.durationSeconds, 1200);
    });

    test('outro usuário recebe 404 e nada muda', () async {
      final patch = await call(
        'PATCH',
        token: 'token-b',
        path: '/workouts/$id',
        body: {'durationSeconds': 5},
      );
      expect(patch.statusCode, 404);
      expect((await json(patch))['code'], 'workout_not_found');
      expect(await status('DELETE', '/workouts/$id', token: 'token-b'), 404);
      expect(
        await status('POST', '/workouts/$id/restore', token: 'token-b'),
        404,
      );
      expect(store.saved.single.durationSeconds, 1200);
      expect(store.rows.single.deletedAt, isNull);
    });

    test('PATCH troca as séries e mantém o que não foi enviado', () async {
      final r = await call(
        'PATCH',
        token: 'token-a',
        path: '/workouts/$id',
        body: {
          'performedAt': '2026-08-10T09:30:00Z',
          'exercises': [
            {
              'name': 'Agachamento',
              'muscleGroup': 'Pernas',
              'sets': [
                {'repetitions': 5, 'loadKg': 100},
                {'repetitions': 5, 'loadKg': 105},
                {'repetitions': 3, 'loadKg': 110},
              ],
            },
          ],
        },
      );
      expect(r.statusCode, 200);
      final w = await json(r);
      expect(w['id'], id);
      expect(w['performed_at'], '2026-08-10T09:30:00.000Z');
      expect(w['duration_seconds'], 1200);
      final ex = w['exercises'] as List;
      expect(ex.single['name'], 'Agachamento');
      expect(ex.single['sets'], [
        {'repetitions': 5, 'loadKg': 100.0},
        {'repetitions': 5, 'loadKg': 105.0},
        {'repetitions': 3, 'loadKg': 110.0},
      ]);
    });

    test('PATCH só de duração preserva exercícios e ordem', () async {
      final r = await call(
        'PATCH',
        token: 'token-a',
        path: '/workouts/$id',
        body: {'durationSeconds': 99},
      );
      final w = await json(r);
      expect(w['duration_seconds'], 99);
      expect((w['exercises'] as List).map((e) => e['name']), [
        'Supino',
        'Remada',
      ]);
    });

    test('PATCH revalida o resultado final como o POST', () async {
      for (final body in <Map<String, Object?>>[
        {},
        {'category': 'running'},
        {'category': 'yoga'},
        {'durationSeconds': 90000},
        {'performedAt': 'ontem'},
        {'performedAt': '2999-01-01T00:00:00Z'},
        {
          'exercises': [
            {
              'name': 'x',
              'muscleGroup': 'Peito',
              'sets': 1,
              'repetitions': 1,
              'loadKg': 1,
            },
          ],
        },
      ]) {
        final r = await call(
          'PATCH',
          token: 'token-a',
          path: '/workouts/$id',
          body: body,
        );
        expect(r.statusCode, 400, reason: '$body');
        expect((await json(r))['code'], 'validation_failed');
      }
      expect(store.saved.single.category, 'strength');
      final ok = await call(
        'PATCH',
        token: 'token-a',
        path: '/workouts/$id',
        body: {'category': 'running', 'distanceMeters': 5000},
      );
      expect(ok.statusCode, 200);
      final w = await json(ok);
      expect(w['category'], 'running');
      expect(w['distance_meters'], 5000.0);
      expect(w['exercises'], isEmpty);
    });

    test('id inválido ou inexistente = 404', () async {
      for (final p in ['nao-uuid', '00000000-0000-0000-0000-00000000ffff']) {
        expect(
          await status('PATCH', '/workouts/$p', body: {'durationSeconds': 1}),
          404,
        );
        expect(await status('DELETE', '/workouts/$p'), 404);
        expect(await status('POST', '/workouts/$p/restore'), 404);
      }
    });

    test('DELETE = 204, some da lista, repete 404; restore devolve', () async {
      expect(await status('DELETE', '/workouts/$id'), 204);
      expect(await status('DELETE', '/workouts/$id'), 404);
      expect(
        (await json(await call('GET', token: 'token-a')))['items'],
        isEmpty,
      );
      expect(
        await status('PATCH', '/workouts/$id', body: {'durationSeconds': 1}),
        404,
      );
      final r = await call(
        'POST',
        token: 'token-a',
        path: '/workouts/$id/restore',
      );
      expect(r.statusCode, 200);
      expect((await json(r))['id'], id);
      expect(
        (await json(await call('GET', token: 'token-a')))['items'],
        hasLength(1),
      );
      // Já ativo: nada a desfazer.
      expect(await status('POST', '/workouts/$id/restore'), 404);
    });

    test('restore expirado = 404', () async {
      await call('DELETE', token: 'token-a', path: '/workouts/$id');
      store.now = store.now.add(
        const Duration(seconds: restoreWindowSeconds + 1),
      );
      expect(await status('POST', '/workouts/$id/restore'), 404);
      expect(
        (await json(await call('GET', token: 'token-a')))['items'],
        isEmpty,
      );
    });

    test('GET filtra por category e pagina com limit/before', () async {
      await call(
        'POST',
        token: 'token-a',
        body: {'category': 'running', 'distanceMeters': 3000},
      );
      await call('POST', token: 'token-a', body: strength());
      final runs = await json(
        await call('GET', token: 'token-a', path: '/workouts?category=running'),
      );
      expect((runs['items'] as List).single['category'], 'running');
      final p1 = await json(
        await call('GET', token: 'token-a', path: '/workouts?limit=2'),
      );
      expect(p1['items'], hasLength(2));
      final next = Uri.encodeQueryComponent(p1['next_before'] as String);
      final p2 = await json(
        await call(
          'GET',
          token: 'token-a',
          path: '/workouts?limit=2&before=$next',
        ),
      );
      expect(p2['items'], hasLength(1));
      expect(p2['next_before'], isNull);
      for (final q in [
        'category=yoga',
        'limit=0',
        'limit=101',
        'limit=x',
        'before=ontem',
      ]) {
        expect(await status('GET', '/workouts?$q'), 400, reason: q);
      }
    });
  });
}
