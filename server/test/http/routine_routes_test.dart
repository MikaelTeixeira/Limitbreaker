import 'dart:convert';

import 'package:limit_breaker_local_api/http/routine_routes.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

const _sessionId = '11111111-1111-1111-1111-111111111111';

class _MemoryStore implements RoutineStore {
  final routines = <String, Map<String, Routine>>{};
  final deleted = <String, Map<String, Routine>>{};
  var expired = false;
  var _n = 0;

  @override
  Future<Routine> create(
    String profileId,
    String name,
    List<RoutineExercise> exercises, {
    List<int> weekdays = const [],
  }) async {
    final mine = routines.putIfAbsent(profileId, () => {});
    if (mine.length >= maxRoutinesPerProfile) throw const RoutineLimitReached();
    if (mine.values.any((r) => r.name.toLowerCase() == name.toLowerCase())) {
      throw const RoutineNameTaken();
    }
    final id = '00000000-0000-0000-0000-${(++_n).toString().padLeft(12, '0')}';
    final now = DateTime.utc(2026, 8, 17);
    return mine[id] = Routine(
      id: id,
      name: name,
      category: 'strength',
      exercises: exercises,
      createdAt: now,
      updatedAt: now,
      weekdays: weekdays,
    );
  }

  @override
  Future<List<Routine>> today(String profileId, int weekday) async =>
      (routines[profileId] ?? {}).values
          .where((r) => r.weekdays.contains(weekday))
          .toList();

  @override
  Future<List<Routine>> list(String profileId) async =>
      (routines[profileId] ?? {}).values.toList();

  @override
  Future<bool> delete(String profileId, String routineId) async {
    final r = routines[profileId]?.remove(routineId);
    if (r != null) deleted.putIfAbsent(profileId, () => {})[routineId] = r;
    return r != null;
  }

  @override
  Future<Routine?> update(
    String profileId,
    String routineId, {
    String? name,
    List<int>? weekdays,
  }) async {
    final mine = routines[profileId];
    final r = mine?[routineId];
    if (r == null) return null;
    if (name != null &&
        mine!.values.any(
          (x) =>
              x.id != routineId && x.name.toLowerCase() == name.toLowerCase(),
        )) {
      throw const RoutineNameTaken();
    }
    return mine![routineId] = Routine(
      id: r.id,
      name: name ?? r.name,
      weekdays: weekdays ?? r.weekdays,
      category: r.category,
      exercises: r.exercises,
      createdAt: r.createdAt,
      updatedAt: r.updatedAt,
    );
  }

  @override
  Future<Routine?> restore(String profileId, String routineId) async {
    final r = expired ? null : deleted[profileId]?[routineId];
    if (r == null) return null;
    final mine = routines.putIfAbsent(profileId, () => {});
    if (mine.values.any((x) => x.name.toLowerCase() == r.name.toLowerCase())) {
      throw const RoutineNameTaken();
    }
    deleted[profileId]!.remove(routineId);
    return mine[routineId] = r;
  }

  @override
  Future<List<RoutineExercise>?> workoutExercises(
    String profileId,
    String sessionId,
  ) async => profileId == 'profile-a' && sessionId == _sessionId
      ? [_exercise()]
      : null;

  @override
  Future<LastWorkout?> lastWorkout(String profileId, String category) async =>
      profileId == 'profile-a' && category == 'strength'
      ? LastWorkout(
          id: _sessionId,
          category: 'strength',
          performedAt: DateTime.utc(2026, 8, 16),
          durationSeconds: 3000,
          exercises: [_exercise()],
        )
      : null;
}

RoutineExercise _exercise() => const RoutineExercise(
  name: 'Supino reto',
  muscleGroup: 'Peito',
  sets: [RoutineSet(repetitions: 10, loadKg: 40)],
);

Map<String, Object?> _body({String name = 'Treino A'}) => {
  'name': name,
  'exercises': [
    {
      'name': 'Supino reto',
      'muscleGroup': 'Peito',
      'sets': [
        {'repetitions': 10, 'loadKg': 40},
        {'repetitions': 8, 'loadKg': 42.5},
      ],
    },
  ],
};

void main() {
  late _MemoryStore store;
  late Handler handler;

  setUp(() {
    store = _MemoryStore();
    final routes = RoutineRoutes(
      resolveProfile: (request) async =>
          switch (request.headers['authorization']) {
            'Bearer token-a' => 'profile-a',
            'Bearer token-b' => 'profile-b',
            _ => null,
          },
      store: store,
      // 2026-10-10 é sábado (6); 01:00 UTC ainda é sexta (5) em São Paulo.
      now: () => DateTime.utc(2026, 10, 10, 1),
    );
    handler =
        (Router()
              ..get('/workouts/last', routes.lastWorkout)
              ..get('/routines/today', routes.today)
              ..get('/routines', routes.list)
              ..post('/routines', routes.create)
              ..post('/routines/from-workout/<sessionId>', routes.fromWorkout)
              ..post('/routines/<id>/restore', routes.restore)
              ..patch('/routines/<id>', routes.rename)
              ..delete('/routines/<id>', routes.delete))
            .call;
  });

  Future<Response> call(
    String method,
    String path, {
    String? token,
    Object? body,
  }) async => handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {if (token != null) 'authorization': 'Bearer $token'},
      body: body == null ? null : jsonEncode(body),
    ),
  );

  Future<Map> json(Response r) async => jsonDecode(await r.readAsString());

  test('sem token ou token inválido responde 401 em todas as rotas', () async {
    for (final (method, path) in [
      ('GET', '/routines'),
      ('POST', '/routines'),
      ('POST', '/routines/from-workout/$_sessionId'),
      ('DELETE', '/routines/$_sessionId'),
      ('POST', '/routines/$_sessionId/restore'),
      ('PATCH', '/routines/$_sessionId'),
      ('GET', '/workouts/last?category=strength'),
    ]) {
      for (final token in [null, 'desconhecido']) {
        final r = await call(method, path, token: token, body: _body());
        expect(r.statusCode, 401, reason: '$method $path');
        expect((await json(r))['code'], 'unauthorized');
      }
    }
    expect(store.routines, isEmpty);
  });

  test('cria, lista e exclui logicamente a própria rotina', () async {
    final created = await call(
      'POST',
      '/routines',
      token: 'token-a',
      body: _body(),
    );
    expect(created.statusCode, 201);
    final routine = await json(created);
    expect(routine['exercises'][0]['sets'], hasLength(2));

    final list = await json(await call('GET', '/routines', token: 'token-a'));
    expect(list['items'], hasLength(1));

    final del = await call(
      'DELETE',
      '/routines/${routine['id']}',
      token: 'token-a',
    );
    expect(del.statusCode, 204);
    final after = await json(await call('GET', '/routines', token: 'token-a'));
    expect(after['items'], isEmpty);
  });

  test('outro usuário não lê, apaga nem usa treino de outro', () async {
    final routine = await json(
      await call('POST', '/routines', token: 'token-a', body: _body()),
    );
    final listB = await json(await call('GET', '/routines', token: 'token-b'));
    expect(listB['items'], isEmpty);
    final del = await call(
      'DELETE',
      '/routines/${routine['id']}',
      token: 'token-b',
    );
    expect(del.statusCode, 404);
    expect(store.routines['profile-a'], hasLength(1));

    final other = await call(
      'POST',
      '/routines/from-workout/$_sessionId',
      token: 'token-b',
      body: {'name': 'Copia'},
    );
    expect(other.statusCode, 404);
    final last = await call('GET', '/workouts/last', token: 'token-b');
    expect(last.statusCode, 404);

    // Identidade no corpo é ignorada.
    final forged = {..._body(name: 'Forjada'), 'profileId': 'profile-a'};
    await call('POST', '/routines', token: 'token-b', body: forged);
    expect(store.routines['profile-b'], hasLength(1));
    expect(store.routines['profile-a'], hasLength(1));
  });

  test('nome duplicado responde 409 sem criar outra', () async {
    await call('POST', '/routines', token: 'token-a', body: _body());
    final dup = await call(
      'POST',
      '/routines',
      token: 'token-a',
      body: _body(name: 'treino a'),
    );
    expect(dup.statusCode, 409);
    expect((await json(dup))['code'], 'routine_name_taken');
    expect(store.routines['profile-a'], hasLength(1));
    // Outro usuário pode usar o mesmo nome.
    final other = await call(
      'POST',
      '/routines',
      token: 'token-b',
      body: _body(),
    );
    expect(other.statusCode, 201);
  });

  test('validação 422 devolve fields', () async {
    final bad = await call(
      'POST',
      '/routines',
      token: 'token-a',
      body: {
        'name': ' ',
        'exercises': [
          {'name': 'x', 'muscleGroup': 'Peito', 'sets': []},
        ],
      },
    );
    expect(bad.statusCode, 422);
    final j = await json(bad);
    expect(j['code'], 'validation_failed');
    expect(j['fields'], containsPair('name', isA<String>()));
    expect(j['fields'], contains('exercises[0].name'));
    expect(j['fields'], contains('exercises[0].sets'));

    final noList = await call(
      'POST',
      '/routines',
      token: 'token-a',
      body: {'name': 'Ok'},
    );
    expect((await json(noList))['fields'], contains('exercises'));
    expect(store.routines, isEmpty);
  });

  test('salva treino existente como rotina e lê o último treino', () async {
    final saved = await call(
      'POST',
      '/routines/from-workout/$_sessionId',
      token: 'token-a',
      body: {'name': 'Do treino'},
    );
    expect(saved.statusCode, 201);
    expect((await json(saved))['exercises'][0]['name'], 'Supino reto');

    final noName = await call(
      'POST',
      '/routines/from-workout/$_sessionId',
      token: 'token-a',
      body: {},
    );
    expect(noName.statusCode, 422);

    final last = await json(
      await call('GET', '/workouts/last?category=strength', token: 'token-a'),
    );
    expect(last['id'], _sessionId);
    expect(last['exercises'], hasLength(1));
    final badCategory = await call(
      'GET',
      '/workouts/last?category=x',
      token: 'token-a',
    );
    expect(badCategory.statusCode, 422);
  });

  test(
    'restaura exclusão recente; 404 para outro usuário ou janela expirada; 409 se nome reutilizado',
    () async {
      final id = (await json(
        await call('POST', '/routines', token: 'token-a', body: _body()),
      ))['id'];
      await call('DELETE', '/routines/$id', token: 'token-a');

      final other = await call(
        'POST',
        '/routines/$id/restore',
        token: 'token-b',
      );
      expect(other.statusCode, 404);

      await call('POST', '/routines', token: 'token-a', body: _body());
      final taken = await call(
        'POST',
        '/routines/$id/restore',
        token: 'token-a',
      );
      expect(taken.statusCode, 409);
      expect((await json(taken))['code'], 'routine_name_taken');

      final newId = (store.routines['profile-a']!.keys.single);
      await call('DELETE', '/routines/$newId', token: 'token-a');
      final ok = await call('POST', '/routines/$id/restore', token: 'token-a');
      expect(ok.statusCode, 200);
      expect((await json(ok))['id'], id);

      await call('DELETE', '/routines/$id', token: 'token-a');
      store.expired = true;
      final late = await call(
        'POST',
        '/routines/$id/restore',
        token: 'token-a',
      );
      expect(late.statusCode, 404);
      expect(
        (await call(
          'POST',
          '/routines/xyz/restore',
          token: 'token-a',
        )).statusCode,
        404,
      );
    },
  );

  test('limites: 51ª rotina e 31 séries respondem 422 com fields', () async {
    for (var i = 0; i < maxRoutinesPerProfile; i++) {
      final r = await call(
        'POST',
        '/routines',
        token: 'token-a',
        body: _body(name: 'Rotina $i'),
      );
      expect(r.statusCode, 201);
    }
    final over = await call(
      'POST',
      '/routines',
      token: 'token-a',
      body: _body(name: 'Extra'),
    );
    expect(over.statusCode, 422);
    expect((await json(over))['fields'], contains('routines'));

    final tooMany = _body(name: 'Muitas');
    ((tooMany['exercises'] as List)[0] as Map)['sets'] = [
      for (var i = 0; i < maxSetsPerExercise + 1; i++)
        {'repetitions': 5, 'loadKg': 10},
    ];
    final r = await call('POST', '/routines', token: 'token-b', body: tooMany);
    expect(r.statusCode, 422);
    expect((await json(r))['fields'], contains('exercises[0].sets'));
  });

  test(
    'PATCH renomeia; 409 duplicado, 404 outro usuário, 422 nome inválido',
    () async {
      final a = (await json(
        await call('POST', '/routines', token: 'token-a', body: _body()),
      ))['id'];
      await call(
        'POST',
        '/routines',
        token: 'token-a',
        body: _body(name: 'Treino B'),
      );

      final ok = await call(
        'PATCH',
        '/routines/$a',
        token: 'token-a',
        body: {'name': '  Treino C '},
      );
      expect(ok.statusCode, 200);
      expect((await json(ok))['name'], 'Treino C');
      // Mesmo nome com outra caixa na própria rotina é permitido.
      final same = await call(
        'PATCH',
        '/routines/$a',
        token: 'token-a',
        body: {'name': 'treino c'},
      );
      expect(same.statusCode, 200);

      final dup = await call(
        'PATCH',
        '/routines/$a',
        token: 'token-a',
        body: {'name': 'treino b'},
      );
      expect(dup.statusCode, 409);
      expect((await json(dup))['code'], 'routine_name_taken');

      final other = await call(
        'PATCH',
        '/routines/$a',
        token: 'token-b',
        body: {'name': 'Roubada'},
      );
      expect(other.statusCode, 404);
      expect(store.routines['profile-a']![a]!.name, 'treino c');

      final bad = await call(
        'PATCH',
        '/routines/$a',
        token: 'token-a',
        body: {'name': 'x'},
      );
      expect(bad.statusCode, 422);
      expect((await json(bad))['fields'], contains('name'));
    },
  );

  group('weekdays', () {
    Future<String> create(Object? weekdays, [String name = 'Treino A']) async {
      final body = _body(name: name)..['weekdays'] = weekdays;
      final r = await call('POST', '/routines', token: 'token-a', body: body);
      expect(r.statusCode, 201);
      return (await json(r))['id'] as String;
    }

    test('criação sem weekdays devolve [] (retrocompatível)', () async {
      final r = await call(
        'POST',
        '/routines',
        token: 'token-a',
        body: _body(),
      );
      expect((await json(r))['weekdays'], <int>[]);
    });

    test('criação ordena weekdays e listagem os devolve', () async {
      await create([5, 1]);
      final list = await json(await call('GET', '/routines', token: 'token-a'));
      expect((list['items'] as List).first['weekdays'], [1, 5]);
    });

    test('valores inválidos respondem 422 em POST e PATCH', () async {
      final id = await create([1]);
      for (final bad in [
        [0],
        [8],
        [1, 1],
        [1.5],
        ['1'],
        'segunda',
        null,
        [1, 2, 3, 4, 5, 6, 7, 1],
      ]) {
        final post = await call(
          'POST',
          '/routines',
          token: 'token-a',
          body: _body(name: 'Outra')..['weekdays'] = bad,
        );
        expect(post.statusCode, 422, reason: '$bad');
        expect((await json(post))['fields'], contains('weekdays'));
        final patch = await call(
          'PATCH',
          '/routines/$id',
          token: 'token-a',
          body: {'weekdays': bad},
        );
        expect(patch.statusCode, 422, reason: '$bad');
      }
      final empty = await call(
        'PATCH',
        '/routines/$id',
        token: 'token-a',
        body: <String, Object?>{},
      );
      expect(empty.statusCode, 422);
    });

    test('PATCH substitui o conjunto e preserva o nome', () async {
      final id = await create([1, 2]);
      final r = await call(
        'PATCH',
        '/routines/$id',
        token: 'token-a',
        body: {
          'weekdays': [7],
        },
      );
      final body = await json(r);
      expect(body['weekdays'], [7]);
      expect(body['name'], 'Treino A');
      final cleared = await call(
        'PATCH',
        '/routines/$id',
        token: 'token-a',
        body: {'weekdays': []},
      );
      expect((await json(cleared))['weekdays'], <int>[]);
    });

    test('GET /routines/today usa weekday informado ou São Paulo', () async {
      await create([5]);
      await create([3], 'Treino B');
      Future<Map> today(String query) async =>
          json(await call('GET', '/routines/today$query', token: 'token-a'));
      final byDefault = await today('');
      expect(byDefault['weekday'], 5);
      expect((byDefault['items'] as List), hasLength(1));
      expect((await today('?weekday=3'))['items'], hasLength(1));
      expect((await today('?weekday=2'))['items'], isEmpty);
      for (final bad in ['0', '8', 'x']) {
        final r = await call(
          'GET',
          '/routines/today?weekday=$bad',
          token: 'token-a',
        );
        expect(r.statusCode, 422);
      }
      expect((await call('GET', '/routines/today')).statusCode, 401);
    });
  });
}
