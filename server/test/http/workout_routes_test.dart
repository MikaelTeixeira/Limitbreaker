import 'dart:convert';

import 'package:limit_breaker_local_api/http/workout_routes.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
import 'package:limit_breaker_local_api/workouts/workout_store.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

class _MemoryStore implements WorkoutStore {
  final saved = <String, List<LastWorkout>>{};

  @override
  Future<List<LastWorkout>> list(String profileId) async =>
      saved[profileId] ?? [];

  @override
  Future<String> create(
    String profileId, {
    required String category,
    required int durationSeconds,
    double? distanceMeters,
    required List<RoutineExercise> exercises,
  }) async {
    final id = 'w${saved.values.fold<int>(0, (n, l) => n + l.length)}';
    saved
        .putIfAbsent(profileId, () => [])
        .add(
          LastWorkout(
            id: id,
            category: category,
            performedAt: DateTime.utc(2026, 8, 17),
            durationSeconds: durationSeconds,
            distanceMeters: distanceMeters,
            exercises: exercises,
          ),
        );
    return id;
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
              ..post('/workouts', routes.create))
            .call;
  });

  Future<Response> call(String method, {String? token, Object? body}) async =>
      handler(
        Request(
          method,
          Uri.parse('http://localhost/workouts'),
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
    final sets = store.saved['profile-a']!.single.exercises.single.sets;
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
}
