import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/http/routine_routes.dart';
import 'package:limit_breaker_local_api/http/workout_routes.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
import 'package:limit_breaker_local_api/workouts/workout_store.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

String? _databaseUrl() {
  final env = Platform.environment['DATABASE_URL'];
  if (env != null && env.isNotEmpty) return env;
  final file = File('.env');
  if (!file.existsSync()) return null;
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('DATABASE_URL=')) return line.substring(13).trim();
  }
  return null;
}

Future<void> main() async {
  final url = _databaseUrl();
  Connection? db;
  String? skip = url == null ? 'DATABASE_URL não definido.' : null;
  if (url != null) {
    try {
      db = await Connection.openFromUrl(
        url.contains('?') ? '$url&sslmode=disable' : '$url?sslmode=disable',
      );
      final column = await db.execute(
        "select 1 from information_schema.columns where table_name = 'workout_sessions' and column_name = 'deleted_at'",
      );
      if (column.isEmpty) skip = 'Migração 202608170007 ainda não aplicada.';
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('PostgresWorkoutStore histórico (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final profiles = <String, String>{};
    late Handler handler;

    Future<void> createProfile(String label) async {
      final p = await db!.execute(
        Sql.named(
          "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Teste', 20, 170, 60) returning id::text",
        ),
        parameters: {'e': 'wh-$label-$suffix@example.test'},
      );
      profiles['token-$label'] = p.first[0] as String;
    }

    setUpAll(() async {
      await createProfile('a');
      await createProfile('b');
      String? resolve(Request r) =>
          profiles[(r.headers['authorization'] ?? '').replaceFirst(
            'Bearer ',
            '',
          )];
      final store = PostgresWorkoutStore(db!);
      final workouts = WorkoutRoutes(
        resolveProfile: (r) async => resolve(r),
        store: store,
      );
      final routines = RoutineRoutes(
        resolveProfile: (r) async => resolve(r),
        store: PostgresRoutineStore(db),
      );
      handler =
          (Router()
                ..get('/workouts', workouts.list)
                ..post('/workouts', workouts.create)
                ..get('/workouts/last', routines.lastWorkout)
                ..patch('/workouts/<id>', workouts.update)
                ..delete('/workouts/<id>', workouts.delete)
                ..post('/workouts/<id>/restore', workouts.restore))
              .call;
    });

    tearDownAll(() async {
      for (final id in profiles.values) {
        await db!.execute(
          Sql.named('delete from app_profiles where id = @id'),
          parameters: {'id': id},
        );
      }
      await db!.close();
    });

    Future<Response> call(
      String method,
      String path,
      String token, [
      Object? body,
    ]) => Future.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {'authorization': 'Bearer $token'},
          body: body == null ? null : jsonEncode(body),
        ),
      ),
    );
    Future<Map> json(Response r) async => jsonDecode(await r.readAsString());
    Future<List> items(String token, [String query = '']) async =>
        (await json(await call('GET', '/workouts$query', token)))['items']
            as List;

    Map<String, Object?> strength(List<List<int>> sets) => {
      'category': 'strength',
      'durationSeconds': 600,
      'exercises': [
        {
          'name': 'Supino',
          'muscleGroup': 'Peito',
          'sets': [
            for (final s in sets) {'repetitions': s[0], 'loadKg': s[1]},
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

    Future<String> create(String token, Object body) async =>
        (await json(await call('POST', '/workouts', token, body)))['id']
            as String;

    test('edição troca séries, ordem e campos numa transação', () async {
      final id = await create(
        'token-a',
        strength([
          [10, 40],
          [8, 45],
        ]),
      );
      final r = await call('PATCH', '/workouts/$id', 'token-a', {
        'performedAt': '2026-01-05T08:00:00Z',
        'durationSeconds': 3000,
        'exercises': [
          {
            'name': 'Remada',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 6, 'loadKg': 70},
            ],
          },
          {
            'name': 'Supino',
            'muscleGroup': 'Peito',
            'sets': [
              {'repetitions': 5, 'loadKg': 80},
              {'repetitions': 4, 'loadKg': 85},
              {'repetitions': 3, 'loadKg': 90},
            ],
          },
        ],
      });
      expect(r.statusCode, 200);
      final w = await json(r);
      expect(w['performed_at'], '2026-01-05T08:00:00.000Z');
      expect(w['duration_seconds'], 3000);
      expect((w['exercises'] as List).map((e) => e['name']), [
        'Remada',
        'Supino',
      ]);
      expect((w['exercises'] as List)[1]['sets'], [
        {'repetitions': 5, 'loadKg': 80.0},
        {'repetitions': 4, 'loadKg': 85.0},
        {'repetitions': 3, 'loadKg': 90.0},
      ]);
      final count = await db!.execute(
        Sql.named(
          'select count(*)::int from workout_exercises where workout_session_id = @id',
        ),
        parameters: {'id': id},
      );
      expect(count.first[0], 2);
      final list = (await items('token-a')).firstWhere((x) => x['id'] == id);
      expect(list['exercises'], w['exercises']);
    });

    test('edição inválida não altera nada (rollback por validação)', () async {
      final id = await create(
        'token-a',
        strength([
          [10, 40],
        ]),
      );
      final bad = await call('PATCH', '/workouts/$id', 'token-a', {
        'durationSeconds': 1,
        'exercises': [
          {'name': 'x', 'muscleGroup': 'Peito', 'sets': []},
        ],
      });
      expect(bad.statusCode, 400);
      final w = (await items('token-a')).firstWhere((x) => x['id'] == id);
      expect(w['duration_seconds'], 600);
      expect((w['exercises'] as List), hasLength(2));
    });

    test(
      'outro usuário: 404 em PATCH, DELETE e restore; dados intactos',
      () async {
        final id = await create(
          'token-a',
          strength([
            [10, 40],
          ]),
        );
        expect(
          (await call('PATCH', '/workouts/$id', 'token-b', {
            'durationSeconds': 1,
          })).statusCode,
          404,
        );
        expect(
          (await call('DELETE', '/workouts/$id', 'token-b')).statusCode,
          404,
        );
        await call('DELETE', '/workouts/$id', 'token-a');
        expect(
          (await call('POST', '/workouts/$id/restore', 'token-b')).statusCode,
          404,
        );
        expect(await items('token-b'), isEmpty);
        expect(
          (await call('POST', '/workouts/$id/restore', 'token-a')).statusCode,
          200,
        );
      },
    );

    test(
      'exclusão lógica: some de list e last; restore em 60 s mantém a posição',
      () async {
        final older = await create(
          'token-b',
          strength([
            [10, 40],
          ]),
        );
        final newer = await create(
          'token-b',
          strength([
            [8, 50],
          ]),
        );
        expect((await items('token-b')).map((x) => x['id']), [newer, older]);
        final stamp = await db!.execute(
          Sql.named(
            'select performed_at, updated_at from workout_sessions where id = @id',
          ),
          parameters: {'id': newer},
        );

        expect(
          (await call('DELETE', '/workouts/$newer', 'token-b')).statusCode,
          204,
        );
        expect(
          (await call('DELETE', '/workouts/$newer', 'token-b')).statusCode,
          404,
        );
        expect((await items('token-b')).map((x) => x['id']), [older]);
        expect(
          (await json(await call('GET', '/workouts/last', 'token-b')))['id'],
          older,
        );
        final row = await db.execute(
          Sql.named(
            'select deleted_at is not null from workout_sessions where id = @id',
          ),
          parameters: {'id': newer},
        );
        expect(row.first[0], true);

        expect(
          (await call(
            'POST',
            '/workouts/$newer/restore',
            'token-b',
          )).statusCode,
          200,
        );
        expect((await items('token-b')).map((x) => x['id']), [newer, older]);
        final after = await db.execute(
          Sql.named(
            'select performed_at, updated_at from workout_sessions where id = @id',
          ),
          parameters: {'id': newer},
        );
        expect(after.first[0], stamp.first[0]);
        expect(after.first[1], stamp.first[1]);
      },
    );

    test('restore expirado = 404 e treino segue excluído', () async {
      final id = await create(
        'token-a',
        strength([
          [10, 40],
        ]),
      );
      await call('DELETE', '/workouts/$id', 'token-a');
      await db!.execute(
        Sql.named(
          "update workout_sessions set deleted_at = now() - interval '61 seconds' where id = @id",
        ),
        parameters: {'id': id},
      );
      expect(
        (await call('POST', '/workouts/$id/restore', 'token-a')).statusCode,
        404,
      );
      expect((await items('token-a')).where((x) => x['id'] == id), isEmpty);
      expect(
        (await call('PATCH', '/workouts/$id', 'token-a', {
          'durationSeconds': 1,
        })).statusCode,
        404,
      );
    });

    test('GET filtra por categoria e pagina por performed_at', () async {
      await createProfile('c');
      final ids = <String>[];
      for (var i = 0; i < 3; i++) {
        final id = await create(
          'token-c',
          strength([
            [10, 40],
          ]),
        );
        ids.add(id);
        await call('PATCH', '/workouts/$id', 'token-c', {
          'performedAt': '2026-02-0${i + 1}T10:00:00Z',
        });
      }
      await create('token-c', {'category': 'running', 'distanceMeters': 5000});
      expect(
        (await items('token-c', '?category=running')).single['category'],
        'running',
      );
      final run = await items('token-c', '?category=strength');
      expect(run.map((x) => x['id']), ids.reversed);

      final p1 = await json(
        await call('GET', '/workouts?limit=2&category=strength', 'token-c'),
      );
      expect((p1['items'] as List).map((x) => x['id']), [ids[2], ids[1]]);
      final next = Uri.encodeQueryComponent(p1['next_before'] as String);
      final p2 = await json(
        await call(
          'GET',
          '/workouts?limit=2&category=strength&before=$next',
          'token-c',
        ),
      );
      expect((p2['items'] as List).map((x) => x['id']), [ids[0]]);
      expect(p2['next_before'], isNull);
    });

    test('PATCH renova updated_at; corrida sem exercícios', () async {
      final id = await create(
        'token-a',
        strength([
          [10, 40],
        ]),
      );
      final before = await db!.execute(
        Sql.named('select updated_at from workout_sessions where id = @id'),
        parameters: {'id': id},
      );
      final r = await call('PATCH', '/workouts/$id', 'token-a', {
        'category': 'running',
        'distanceMeters': 10000,
      });
      expect(r.statusCode, 200);
      expect((await json(r))['exercises'], isEmpty);
      final after = await db.execute(
        Sql.named('select updated_at from workout_sessions where id = @id'),
        parameters: {'id': id},
      );
      expect(
        (after.first[0] as DateTime).isAfter(before.first[0] as DateTime),
        true,
      );
    });
  });
}
