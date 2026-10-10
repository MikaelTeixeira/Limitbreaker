import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/http/routine_routes.dart';
import 'package:limit_breaker_local_api/http/workout_routes.dart';
import 'package:limit_breaker_local_api/workouts/workout_store.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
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
      final table = await db.execute(
        "select to_regclass('routine_sets') is not null",
      );
      if (table.first[0] != true) {
        skip = 'Migração 202608170005 ainda não aplicada.';
      }
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('PostgresRoutineStore (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final tokens = <String, String>{};
    late Handler handler;
    late String sessionA;

    Future<String> createProfile(String label) async {
      final p = await db!.execute(
        Sql.named(
          "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Teste', 20, 170, 60) returning id::text",
        ),
        parameters: {'e': 'rt-$label-$suffix@example.test'},
      );
      return tokens['token-$label'] = p.first[0] as String;
    }

    setUpAll(() async {
      final a = await createProfile('a');
      await createProfile('b');
      final ws = await db!.execute(
        Sql.named(
          "insert into workout_sessions (profile_id, category, performed_at, duration_seconds) values (@p, 'strength', now(), 600) returning id::text",
        ),
        parameters: {'p': a},
      );
      sessionA = ws.first[0] as String;
      final we = await db.execute(
        Sql.named(
          "insert into workout_exercises (workout_session_id, position, exercise_name, muscle_group) values (@s, 1, 'Agachamento', 'Pernas') returning id",
        ),
        parameters: {'s': sessionA},
      );
      for (final (n, r, l) in [(1, 10, 60), (2, 8, 65)]) {
        await db.execute(
          Sql.named(
            'insert into workout_sets (workout_exercise_id, set_number, repetitions, load_kg) values (@e, @n, @r, @l)',
          ),
          parameters: {'e': we.first[0], 'n': n, 'r': r, 'l': l},
        );
      }
      final routes = RoutineRoutes(
        resolveProfile: (r) async =>
            tokens[(r.headers['authorization'] ?? '').replaceFirst(
              'Bearer ',
              '',
            )],
        store: PostgresRoutineStore(db),
      );
      final workoutRoutes = WorkoutRoutes(
        resolveProfile: (r) async =>
            tokens[(r.headers['authorization'] ?? '').replaceFirst(
              'Bearer ',
              '',
            )],
        store: PostgresWorkoutStore(db),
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
                ..get('/workouts', workoutRoutes.list)
                ..post('/workouts', workoutRoutes.create)
                ..delete('/routines/<id>', routes.delete))
              .call;
    });

    tearDownAll(() async {
      for (final id in tokens.values) {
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
    Future<String> firstRoutineId(String token) async {
      final items =
          (await json(await call('GET', '/routines', token)))['items'] as List;
      return items.first['id'] as String;
    }

    test(
      'salva treino real como rotina; lista e último treino batem',
      () async {
        final saved = await call(
          'POST',
          '/routines/from-workout/$sessionA',
          'token-a',
          {'name': 'Pernas'},
        );
        expect(saved.statusCode, 201);
        expect((await json(saved))['exercises'][0]['sets'], [
          {'repetitions': 10, 'loadKg': 60.0},
          {'repetitions': 8, 'loadKg': 65.0},
        ]);

        final list = await json(await call('GET', '/routines', 'token-a'));
        expect((list['items'] as List).map((r) => r['name']), ['Pernas']);

        final last = await json(
          await call('GET', '/workouts/last?category=strength', 'token-a'),
        );
        expect(last['id'], sessionA);
        expect(last['exercises'][0]['sets'], hasLength(2));
      },
    );

    test(
      'nome duplicado = 409; após exclusão lógica pode reutilizar',
      () async {
        final dup = await call(
          'POST',
          '/routines/from-workout/$sessionA',
          'token-a',
          {'name': 'pernas'},
        );
        expect(dup.statusCode, 409);

        final id = await firstRoutineId('token-a');
        expect(
          (await call('DELETE', '/routines/$id', 'token-a')).statusCode,
          204,
        );
        expect(
          (await call('DELETE', '/routines/$id', 'token-a')).statusCode,
          404,
        );
        final row = await db!.execute(
          Sql.named(
            'select deleted_at is not null from routines where id = @id',
          ),
          parameters: {'id': id},
        );
        expect(row.first[0], true);
        final again = await call(
          'POST',
          '/routines/from-workout/$sessionA',
          'token-a',
          {'name': 'Pernas'},
        );
        expect(again.statusCode, 201);
      },
    );

    test('outro usuário não lê, apaga nem copia dados do primeiro', () async {
      final id = await firstRoutineId('token-a');
      final listB = await json(await call('GET', '/routines', 'token-b'));
      expect(listB['items'], isEmpty);
      expect(
        (await call('DELETE', '/routines/$id', 'token-b')).statusCode,
        404,
      );
      final steal = await call(
        'POST',
        '/routines/from-workout/$sessionA',
        'token-b',
        {'name': 'Roubada'},
      );
      expect(steal.statusCode, 404);
      expect((await call('GET', '/workouts/last', 'token-b')).statusCode, 404);
      expect(await firstRoutineId('token-a'), id);
    });

    test('cria rotina direta e rejeita token inválido', () async {
      final body = {
        'name': 'Costas',
        'exercises': [
          {
            'name': 'Remada',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 12, 'loadKg': 30},
            ],
          },
        ],
      };
      expect(
        (await call('POST', '/routines', 'token-b', body)).statusCode,
        201,
      );
      expect(
        (await call('POST', '/routines', 'invalido', body)).statusCode,
        401,
      );
    });

    test(
      'restore: janela de 60 s, outro usuário, nome reutilizado, limite',
      () async {
        Map<String, Object?> body(String name) => {
          'name': name,
          'exercises': [
            {
              'name': 'Rosca',
              'muscleGroup': 'Braços',
              'sets': [
                {'repetitions': 10, 'loadKg': 15},
              ],
            },
          ],
        };
        final id = (await json(
          await call('POST', '/routines', 'token-b', body('Janela')),
        ))['id'];
        await call('DELETE', '/routines/$id', 'token-b');
        expect(
          (await call('POST', '/routines/$id/restore', 'token-a')).statusCode,
          404,
        );

        await call('POST', '/routines', 'token-b', body('janela'));
        expect(
          (await call('POST', '/routines/$id/restore', 'token-b')).statusCode,
          409,
        );
        final reused =
            ((await json(await call('GET', '/routines', 'token-b')))['items']
                    as List)
                .firstWhere((r) => r['name'] == 'janela')['id'];
        await call('DELETE', '/routines/$reused', 'token-b');

        final restored = await call('POST', '/routines/$id/restore', 'token-b');
        expect(restored.statusCode, 200);
        expect((await json(restored))['exercises'][0]['sets'], hasLength(1));

        await call('DELETE', '/routines/$id', 'token-b');
        await db!.execute(
          Sql.named(
            "update routines set deleted_at = now() - interval '61 seconds' where id = @id",
          ),
          parameters: {'id': id},
        );
        expect(
          (await call('POST', '/routines/$id/restore', 'token-b')).statusCode,
          404,
        );

        final active =
            ((await json(await call('GET', '/routines', 'token-b')))['items']
                    as List)
                .length;
        for (var i = active; i < maxRoutinesPerProfile; i++) {
          expect(
            (await call(
              'POST',
              '/routines',
              'token-b',
              body('Lote $i'),
            )).statusCode,
            201,
          );
        }
        final over = await call(
          'POST',
          '/routines',
          'token-b',
          body('Excedente'),
        );
        expect(over.statusCode, 422);
        expect((await json(over))['fields'], contains('routines'));
      },
    );

    test('restore mantém a posição original e updated_at', () async {
      Map<String, Object?> body(String name) => {
        'name': name,
        'exercises': [
          {
            'name': 'Remada',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 10, 'loadKg': 20},
            ],
          },
        ],
      };
      final ids = <String>[];
      for (final n in ['Pos A', 'Pos B', 'Pos C']) {
        ids.add(
          (await json(
                await call('POST', '/routines', 'token-a', body(n)),
              ))['id']
              as String,
        );
      }
      Future<List<String>> names() async =>
          ((await json(await call('GET', '/routines', 'token-a')))['items']
                  as List)
              .map((r) => r['name'] as String)
              .where((n) => n.startsWith('Pos '))
              .toList();
      final before = await names();
      expect(before, ['Pos C', 'Pos B', 'Pos A']);
      final stamp = await db!.execute(
        Sql.named('select updated_at from routines where id = @id'),
        parameters: {'id': ids[1]},
      );
      await call('DELETE', '/routines/${ids[1]}', 'token-a');
      expect(await names(), ['Pos C', 'Pos A']);
      expect(
        (await call(
          'POST',
          '/routines/${ids[1]}/restore',
          'token-a',
        )).statusCode,
        200,
      );
      expect(await names(), before);
      final after = await db.execute(
        Sql.named('select updated_at from routines where id = @id'),
        parameters: {'id': ids[1]},
      );
      expect(after.first[0], stamp.first[0]);
    });

    test('PATCH renomeia no banco; 409, 404 e exclusão lógica', () async {
      Map<String, Object?> body(String name) => {
        'name': name,
        'exercises': [
          {
            'name': 'Remada',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 10, 'loadKg': 20},
            ],
          },
        ],
      };
      final a = (await json(
        await call('POST', '/routines', 'token-a', body('Ren A')),
      ))['id'];
      await call('POST', '/routines', 'token-a', body('Ren B'));
      final ok = await call('PATCH', '/routines/$a', 'token-a', {
        'name': 'Ren Z',
      });
      expect(ok.statusCode, 200);
      expect((await json(ok))['exercises'], hasLength(1));
      expect(
        (await call('PATCH', '/routines/$a', 'token-a', {
          'name': 'ren b',
        })).statusCode,
        409,
      );
      expect(
        (await call('PATCH', '/routines/$a', 'token-b', {
          'name': 'Outra',
        })).statusCode,
        404,
      );
      await call('DELETE', '/routines/$a', 'token-a');
      expect(
        (await call('PATCH', '/routines/$a', 'token-a', {
          'name': 'Ren Y',
        })).statusCode,
        404,
      );
    });

    test(
      'POST /workouts: contrato antigo e séries explícitas, ordem estável',
      () async {
        final legacy = await call('POST', '/workouts', 'token-a', {
          'category': 'strength',
          'durationSeconds': 900,
          'exercises': [
            {
              'name': 'Zeta',
              'muscleGroup': 'Peito',
              'sets': 2,
              'repetitions': 10,
              'loadKg': 30,
            },
            {
              'name': 'Alfa',
              'muscleGroup': 'Costas',
              'sets': 1,
              'repetitions': 8,
              'loadKg': 20,
            },
          ],
        });
        expect(legacy.statusCode, 201);
        final explicit = await call('POST', '/workouts', 'token-a', {
          'category': 'strength',
          'durationSeconds': 1200,
          'exercises': [
            {
              'name': 'Mid',
              'muscleGroup': 'Pernas',
              'sets': [
                {'repetitions': 12, 'loadKg': 50},
                {'repetitions': 10, 'loadKg': 55.5},
                {'repetitions': 6, 'loadKg': 60},
              ],
            },
            {
              'name': 'Beta',
              'muscleGroup': 'Ombros',
              'sets': [
                {'repetitions': 15, 'loadKg': 8},
              ],
            },
            {
              'name': 'Aaa',
              'muscleGroup': 'Braços',
              'sets': [
                {'repetitions': 9, 'loadKg': 12},
              ],
            },
          ],
        });
        expect(explicit.statusCode, 201);
        final run = await call('POST', '/workouts', 'token-a', {
          'category': 'running',
          'durationSeconds': 600,
          'distanceMeters': 2000,
        });
        expect(run.statusCode, 201);

        final items =
            (await json(await call('GET', '/workouts', 'token-a')))['items']
                as List;
        final strength = items
            .where((w) => w['category'] == 'strength')
            .toList();
        expect(strength[0]['exercises'].map((e) => e['name']), [
          'Mid',
          'Beta',
          'Aaa',
        ]);
        expect(strength[0]['exercises'][0]['sets'], [
          {'repetitions': 12, 'loadKg': 50.0},
          {'repetitions': 10, 'loadKg': 55.5},
          {'repetitions': 6, 'loadKg': 60.0},
        ]);
        expect(strength[1]['exercises'].map((e) => e['name']), [
          'Zeta',
          'Alfa',
        ]);
        expect(strength[1]['exercises'][0]['sets'], hasLength(2));
        expect(
          items.firstWhere(
            (w) => w['category'] == 'running',
          )['distance_meters'],
          2000.0,
        );

        final last = await json(
          await call('GET', '/workouts/last?category=strength', 'token-a'),
        );
        expect(last['id'], strength[0]['id']);
        expect(last['exercises'].map((e) => e['name']), ['Mid', 'Beta', 'Aaa']);

        expect(
          (await json(await call('GET', '/workouts', 'token-b')))['items'],
          isEmpty,
        );
        expect(
          (await call('POST', '/workouts', 'token-a', {
            'category': 'strength',
            'exercises': [
              {'name': 'Z', 'muscleGroup': 'Peito', 'sets': []},
            ],
          })).statusCode,
          400,
        );
      },
    );

    test('migração 0006 é idempotente', () async {
      final file = File(
        '../database/migrations/202608170006_workout_exercise_position.sql',
      );
      for (final statement in file.readAsStringSync().split(';')) {
        if (statement.trim().isNotEmpty) await db!.execute(statement);
      }
      final nulls = await db!.execute(
        'select count(*) from workout_exercises where position is null',
      );
      expect(nulls.first[0], 0);
    });

    test('weekdays: grava, lista, today, PATCH, exclusão e restore', () async {
      Map<String, Object?> body(String name, Object? days) => {
        'name': name,
        'weekdays': days,
        'exercises': [
          {
            'name': 'Remada',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 10, 'loadKg': 20},
            ],
          },
        ],
      };
      final created = await call(
        'POST',
        '/routines',
        'token-a',
        body('Dia A', [3, 1]),
      );
      expect(created.statusCode, 201);
      final c = await json(created);
      expect(c['weekdays'], [1, 3]);
      final id = c['id'] as String;

      Future<List<String>> today(int d, [String t = 'token-a']) async =>
          ((await json(
                    await call('GET', '/routines/today?weekday=$d', t),
                  ))['items']
                  as List)
              .map((r) => r['name'] as String)
              .toList();
      expect(await today(1), ['Dia A']);
      expect(await today(2), isEmpty);
      expect(await today(1, 'token-b'), isEmpty);

      final patched = await call('PATCH', '/routines/$id', 'token-a', {
        'weekdays': [2],
      });
      expect((await json(patched))['weekdays'], [2]);
      expect(await today(1), isEmpty);
      expect(await today(2), ['Dia A']);

      await call('DELETE', '/routines/$id', 'token-a');
      expect(await today(2), isEmpty);
      final restored = await call('POST', '/routines/$id/restore', 'token-a');
      expect((await json(restored))['weekdays'], [2]);

      final legacy = await call('POST', '/routines', 'token-a', {
        'name': 'Sem dias',
        'exercises': (body('x', null)['exercises']),
      });
      expect((await json(legacy))['weekdays'], <int>[]);
    });

    test('constraint do banco rejeita weekdays inválidos', () async {
      final p = tokens['token-a']!;
      for (final bad in ["'{0}'", "'{8}'", "'{1,1}'", "'{1,2,3,4,5,6,7,1}'"]) {
        await expectLater(
          db!.execute(
            "insert into routines (profile_id, name, weekdays) values ('$p', 'Bad ${bad.hashCode}', $bad)",
          ),
          throwsA(isA<ServerException>()),
          reason: bad,
        );
      }
    });

    test('migração 202610100002 é idempotente', () async {
      final file = File(
        '../database/migrations/202610100002_routine_weekdays.sql',
      );
      for (var i = 0; i < 2; i++) {
        for (final statement in file.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db!.execute(statement);
        }
      }
      final col = await db!.execute(
        "select 1 from information_schema.columns where table_name = 'routines' and column_name = 'weekdays'",
      );
      expect(col, isNotEmpty);
    });
  });
}
