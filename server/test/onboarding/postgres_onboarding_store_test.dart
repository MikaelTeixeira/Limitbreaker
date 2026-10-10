import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/http/onboarding_routes.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_data.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_store.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

const _secret = 'SEGREDO-DE-SAUDE-XYZ';

/// Lê DATABASE_URL do ambiente ou de `server/.env` (nunca imprime o valor).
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

Map<String, Object?> _payload({
  String goal = 'gain_muscle',
  int age = 30,
  Map<String, String>? performance,
}) => {
  'goal': goal,
  if (performance != null) 'performance': performance,
  'profile': {'age': age, 'heightCm': 175, 'weightKg': 72.5},
  'sports': ['running', 'strength', 'cycling'],
  'health': {
    'activityBaseline': 'active',
    'requiresGentleTraining': false,
    'trainingProfile': 2,
    'personal': [
      {'questionId': 'ok', 'status': 'no_problem'},
      {'questionId': 'knee', 'status': 'reported', 'description': _secret},
    ],
    'family': [],
    'limitations': [
      {'region': 'joelho', 'type': 'dor', 'intensity': 4, 'note': _secret},
    ],
  },
  'consent': {'accepted': true, 'version': '2026-08'},
};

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
        "select to_regclass('onboarding_profiles') is not null",
      );
      if (table.first[0] != true) {
        skip = 'Migração 202608170004 ainda não aplicada.';
      } else {
        final migration = File(
          '../database/migrations/202610100001_onboarding_performance.sql',
        );
        for (final statement in migration.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db.execute(statement);
        }
      }
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('PostgresOnboardingStore (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final profiles = <String, String>{}; // token -> profile id
    late OnboardingStore store;
    late Handler handler;
    final logs = <String>[];

    Future<String> createUser(String label) async {
      final p = await db!.execute(
        Sql.named(
          "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Teste', 20, 170, 60) returning id::text",
        ),
        parameters: {'e': 'it-$label-$suffix@example.test'},
      );
      final id = p.first[0] as String;
      await db.execute(
        Sql.named(
          "insert into users (profile_id, username, display_name, password_hash) values (@p, @u, 'Teste', 'x')",
        ),
        parameters: {'p': id, 'u': 'it_${label}_$suffix'},
      );
      profiles['token-$label'] = id;
      return id;
    }

    late String a;
    late String b;

    setUpAll(() async {
      store = PostgresOnboardingStore(db!);
      a = await createUser('a');
      b = await createUser('b');
      final routes = OnboardingRoutes(
        resolveProfile: (r) async =>
            profiles[(r.headers['authorization'] ?? '').replaceFirst(
              'Bearer ',
              '',
            )],
        store: store,
      );
      final router = Router()
        ..get('/me/onboarding', routes.get)
        ..put('/me/onboarding', routes.put)
        ..get('/me/workout-suggestions', routes.suggestions);
      handler = const Pipeline()
          .addMiddleware(
            logRequests(logger: (message, isError) => logs.add(message)),
          )
          .addHandler(router.call);
    });

    tearDownAll(() async {
      for (final id in profiles.values) {
        await db!.execute(
          Sql.named('delete from users where profile_id = @id'),
          parameters: {'id': id},
        );
        await db.execute(
          Sql.named('delete from app_profiles where id = @id'),
          parameters: {'id': id},
        );
      }
      await db!.close();
    });

    Future<Response> call(
      String method,
      String token, [
      Object? body,
    ]) => Future.sync(
      () => handler(
        Request(
          method,
          Uri.parse(
            'http://localhost${method == 'GET' && body == 's' ? '/me/workout-suggestions' : '/me/onboarding'}',
          ),
          headers: {'authorization': 'Bearer $token'},
          body: body is Map ? jsonEncode(body) : null,
        ),
      ),
    );

    test('PUT e GET persistem e devolvem o mesmo onboarding', () async {
      final put = await call('PUT', 'token-a', _payload());
      expect(put.statusCode, 200);
      final get = await call('GET', 'token-a');
      final json = jsonDecode(await get.readAsString()) as Map;
      expect(json['goal'], 'gain_muscle');
      expect(json['profile'], {'age': 30, 'heightCm': 175.0, 'weightKg': 72.5});
      expect((json['sports'] as List).map((s) => s['sport']), [
        'running',
        'strength',
        'cycling',
      ]);
      expect((json['sports'] as List).map((s) => s['weightPercent']), [
        75,
        15,
        10,
      ]);
      expect(json['health']['personal'], hasLength(2));
      expect(json['health']['limitations'], hasLength(1));
      expect(json['consent']['acceptedAt'], isNotNull);

      final ap = await db!.execute(
        Sql.named('select age from app_profiles where id = @id'),
        parameters: {'id': a},
      );
      expect(ap.first[0], 30);

      final sug = await call('GET', 'token-a', 's');
      final items =
          (jsonDecode(await sug.readAsString()) as Map)['items'] as List;
      expect(items.first['sport'], 'running');
    });

    test('segundo PUT substitui sem duplicar linhas', () async {
      final put = await call(
        'PUT',
        'token-a',
        _payload(goal: 'lose_fat', age: 31),
      );
      expect(put.statusCode, 200);
      final json = jsonDecode(
        await (await call('GET', 'token-a')).readAsString(),
      );
      expect(json['goal'], 'lose_fat');
      final count = await db!.execute(
        Sql.named(
          'select count(*) from sport_priorities where profile_id = @id',
        ),
        parameters: {'id': a},
      );
      expect(count.first[0], 3);
    });

    test('performance é salva, devolvida e substituída por nulo', () async {
      final answers = {'experience': '6m2y', 'bench_ratio': 'na'};
      final put = await call(
        'PUT',
        'token-a',
        _payload(goal: 'lose_fat', age: 31, performance: answers),
      );
      expect(put.statusCode, 200);
      expect(jsonDecode(await put.readAsString())['performance'], answers);
      expect((await store.find(a))!.performance, answers);

      await call('PUT', 'token-a', _payload(goal: 'lose_fat', age: 31));
      final json = jsonDecode(
        await (await call('GET', 'token-a')).readAsString(),
      );
      expect(json['performance'], isNull);
    });

    test('migração performance_answers é idempotente', () async {
      final file = File(
        '../database/migrations/202610100001_onboarding_performance.sql',
      );
      for (var i = 0; i < 2; i++) {
        for (final statement in file.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db!.execute(statement);
        }
      }
      final col = await db!.execute(
        "select data_type, is_nullable from information_schema.columns where table_name = 'onboarding_profiles' and column_name = 'performance_answers'",
      );
      expect(col.first[0], 'jsonb');
      expect(col.first[1], 'YES');
    });

    test('falha no meio da gravação desfaz tudo (atômico)', () async {
      final base = (await store.find(a))!;
      // Contorna o validador: modalidade repetida viola unique no 2º insert.
      final broken = OnboardingData(
        goal: 'conditioning',
        age: 44,
        heightCm: 190,
        weightKg: 90,
        sports: const ['running', 'running', 'cycling'],
        activityBaseline: 'sedentary',
        requiresGentleTraining: false,
        trainingProfile: 3,
        personal: const [],
        family: const [],
        consentVersion: 'outra',
      );
      await expectLater(store.save(a, broken), throwsA(isA<ServerException>()));
      final after = (await store.find(a))!;
      expect(after.goal, base.goal);
      expect(after.age, base.age);
      expect(after.trainingProfile, base.trainingProfile);
      expect(after.consentVersion, base.consentVersion);
      expect(after.personal, hasLength(base.personal.length));
      expect(after.sports, base.sports);
    });

    test('outro usuário não vê nem altera os dados', () async {
      final get = await call('GET', 'token-b');
      expect(get.statusCode, 404);
      expect(await get.readAsString(), isNot(contains(_secret)));

      final forged = {..._payload(goal: 'health'), 'profileId': a};
      expect((await call('PUT', 'token-b', forged)).statusCode, 200);
      expect((await store.find(a))!.goal, 'lose_fat');
      expect((await store.find(b))!.goal, 'health');
    });

    test('sem token válido responde 401', () async {
      expect((await call('GET', 'invalido')).statusCode, 401);
      expect((await call('PUT', 'invalido', _payload())).statusCode, 401);
    });

    test('nenhuma resposta de saúde aparece em log', () async {
      final printed = <String>[];
      await runZoned(
        () async {
          await call('PUT', 'token-a', _payload());
          await call('GET', 'token-a');
          await call('PUT', 'token-a', {'goal': _secret});
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );
      expect([...logs, ...printed].join('\n'), isNot(contains(_secret)));
      expect(logs, isNotEmpty);
    });
  });
}
