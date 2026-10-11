import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/friends/friend_store.dart';
import 'package:limit_breaker_local_api/http/friend_routes.dart';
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

Handler _handler(FriendRoutes routes) =>
    (Router()
          ..get('/me/friend-code', routes.code)
          ..get('/friends', routes.list)
          ..delete('/friends/<profileId>', routes.remove)
          ..get('/friends/requests', routes.listRequests)
          ..post('/friends/requests', routes.sendRequest)
          ..post('/friends/requests/<id>/accept', routes.accept)
          ..post('/friends/requests/<id>/decline', routes.decline))
        .call;

Future<void> main() async {
  group('friend_code', () {
    test('gera LB- + 8 caracteres sem ambíguos e valida o formato', () {
      for (var i = 0; i < 200; i++) {
        final code = generateFriendCode();
        expect(RegExp(r'^LB-[A-HJKMNP-Z2-9]{8}$').hasMatch(code), isTrue);
        expect(normalizeFriendCode(code), code);
      }
      expect(normalizeFriendCode(' lb-abcd2345 '), 'LB-ABCD2345');
      for (final bad in [
        'LB-ABCD234',
        'LB-ABCD2340',
        'LB-ABCDI234',
        'XX-ABCD2345',
        null,
        5,
      ]) {
        expect(normalizeFriendCode(bad), isNull, reason: '$bad');
      }
    });

    test('limitador conta tentativas na janela', () {
      var now = DateTime.utc(2026, 10, 10);
      final l = AttemptLimiter(
        max: 2,
        window: const Duration(hours: 1),
        now: () => now,
      );
      expect(l.tryAcquire('a'), isTrue);
      expect(l.tryAcquire('a'), isTrue);
      expect(l.tryAcquire('a'), isFalse);
      expect(l.tryAcquire('b'), isTrue);
      now = now.add(const Duration(hours: 1));
      expect(l.tryAcquire('a'), isTrue);
    });
  });

  final url = _databaseUrl();
  Connection? db;
  String? skip = url == null ? 'DATABASE_URL não definido.' : null;
  if (url != null) {
    try {
      db = await Connection.openFromUrl(
        url.contains('?') ? '$url&sslmode=disable' : '$url?sslmode=disable',
      );
      final t = await db.execute(
        "select to_regclass('friendships') is not null",
      );
      if (t.first[0] != true) skip = 'Migração 202610100004 não aplicada.';
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('Amigos (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final tokens = <String, String>{};
    final codes = <String, String>{};
    late Handler h;
    late FriendRoutes routes;

    setUpAll(() async {
      for (final label in ['a', 'b', 'c', 'd']) {
        final p = await db!.execute(
          Sql.named(
            "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, @n, 20, 170, 60) returning id::text, friend_code",
          ),
          parameters: {
            'e': 'fr-$label-$suffix@example.test',
            'n': 'Nome $label',
          },
        );
        tokens['token-$label'] = p.first[0] as String;
        codes[label] = p.first[1] as String;
        await db.execute(
          Sql.named(
            "insert into users (profile_id, username, display_name, password_hash) values (@p, @u, @n, 'x')",
          ),
          parameters: {
            'p': p.first[0],
            'u': 'fr$label$suffix',
            'n': 'Nome $label',
          },
        );
      }
      routes = FriendRoutes(
        resolveProfile: (r) async =>
            tokens[(r.headers['authorization'] ?? '').replaceFirst(
              'Bearer ',
              '',
            )],
        store: FriendStore(db!),
        limiter: AttemptLimiter(max: 1000),
      );
      h = _handler(routes);
    });

    tearDownAll(() async {
      for (final id in tokens.values) {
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
      String path,
      String? token, [
      Object? body,
    ]) async => h(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {if (token != null) 'authorization': 'Bearer $token'},
        body: body == null ? null : (body is String ? body : jsonEncode(body)),
      ),
    );
    Future<Map> json(Response r) async => jsonDecode(await r.readAsString());
    String id(String label) => tokens['token-$label']!;

    Future<Response> invite(String from, String toLabel) => call(
      'POST',
      '/friends/requests',
      'token-$from',
      {'code': codes[toLabel]},
    );

    test('sem sessão responde 401 em todas as rotas', () async {
      const fake = '00000000-0000-0000-0000-000000000000';
      for (final (m, p) in [
        ('GET', '/me/friend-code'),
        ('GET', '/friends'),
        ('DELETE', '/friends/$fake'),
        ('GET', '/friends/requests'),
        ('POST', '/friends/requests'),
        ('POST', '/friends/requests/$fake/accept'),
        ('POST', '/friends/requests/$fake/decline'),
      ]) {
        expect((await call(m, p, null)).statusCode, 401, reason: '$m $p');
        expect((await call(m, p, 'ruim')).statusCode, 401, reason: '$m $p');
      }
    });

    test('perfil existente ganhou código válido e único', () async {
      final r = await json(await call('GET', '/me/friend-code', 'token-a'));
      expect(r['code'], codes['a']);
      expect(normalizeFriendCode(r['code']), r['code']);
      final dup = await db!.execute(
        'select count(*) from (select friend_code from app_profiles group by 1 having count(*) > 1) d',
      );
      expect(dup.first[0], 0);
    });

    test(
      'validação: JSON inválido 400, código ruim 422, inexistente 404 igual',
      () async {
        expect(
          (await call('POST', '/friends/requests', 'token-a', '{x')).statusCode,
          400,
        );
        for (final body in <Object>[
          {},
          {'code': 'abc'},
          {'code': 5},
          {'code': 'LB-OOOO1111'},
        ]) {
          final r = await call('POST', '/friends/requests', 'token-a', body);
          expect(r.statusCode, 422, reason: '$body');
          expect((await json(r))['code'], 'validation_failed');
        }
        final missing = await call('POST', '/friends/requests', 'token-a', {
          'code': 'LB-AAAAAAAA',
        });
        expect(missing.statusCode, 404);
        expect((await json(missing))['code'], 'code_not_found');
        final lower = await call('POST', '/friends/requests', 'token-a', {
          'code': 'lb-aaaaaaab',
        });
        expect(lower.statusCode, 404);
      },
    );

    test('auto-convite = 422 self_request', () async {
      final r = await invite('a', 'a');
      expect(r.statusCode, 422);
      expect((await json(r))['code'], 'self_request');
    });

    test(
      'fluxo completo: convidar, listar, aceitar, amigos, remover',
      () async {
        final sent = await invite('a', 'b');
        expect(sent.statusCode, 201);
        final req = await json(sent);
        expect(req['direction'], 'sent');
        expect(req['status'], 'pending');
        expect(req['displayName'], 'Nome b');
        expect(req.containsKey('email'), isFalse);

        // Duplicado nas duas direções, sem aceitar automaticamente.
        for (final r in [await invite('a', 'b'), await invite('b', 'a')]) {
          expect(r.statusCode, 409);
          expect((await json(r))['code'], 'request_pending');
        }
        final stillPending = await json(
          await call('GET', '/friends/requests', 'token-b'),
        );
        expect((stillPending['items'] as List).single['direction'], 'received');
        final listA = await json(
          await call('GET', '/friends/requests', 'token-a'),
        );
        expect((listA['items'] as List).single['direction'], 'sent');

        // Terceiro não vê nem responde.
        final listC = await json(
          await call('GET', '/friends/requests', 'token-c'),
        );
        expect(listC['items'], isEmpty);
        for (final action in ['accept', 'decline']) {
          for (final who in ['token-c', 'token-a']) {
            final r = await call(
              'POST',
              '/friends/requests/${req['id']}/$action',
              who,
            );
            expect(r.statusCode, 404, reason: '$who $action');
          }
        }

        final accepted = await call(
          'POST',
          '/friends/requests/${req['id']}/accept',
          'token-b',
        );
        expect(accepted.statusCode, 200);
        final ac = await json(accepted);
        expect(ac['status'], 'accepted');
        expect(ac['respondedAt'], isNotNull);
        expect(
          (await call(
            'POST',
            '/friends/requests/${req['id']}/accept',
            'token-b',
          )).statusCode,
          404,
        );

        expect(
          (await json(
            await call('GET', '/friends/requests', 'token-b'),
          ))['items'],
          isEmpty,
        );
        for (final r in [await invite('a', 'b'), await invite('b', 'a')]) {
          expect(r.statusCode, 409);
          expect((await json(r))['code'], 'already_friends');
        }

        final fa = await json(await call('GET', '/friends', 'token-a'));
        expect((fa['items'] as List).single['profileId'], id('b'));
        expect((fa['me'] as Map)['profileId'], id('a'));
        final fb = await json(await call('GET', '/friends', 'token-b'));
        expect((fb['items'] as List).single['profileId'], id('a'));
        expect(
          (await json(await call('GET', '/friends', 'token-c')))['items'],
          isEmpty,
        );

        // Terceiro não remove amizade alheia.
        expect(
          (await call('DELETE', '/friends/${id('b')}', 'token-c')).statusCode,
          404,
        );
        expect(
          (await call('DELETE', '/friends/${id('a')}', 'token-b')).statusCode,
          204,
        );
        expect(
          (await call('DELETE', '/friends/${id('a')}', 'token-b')).statusCode,
          404,
        );
        expect(
          (await call('DELETE', '/friends/nao-uuid', 'token-b')).statusCode,
          404,
        );
        expect(
          (await json(await call('GET', '/friends', 'token-a')))['items'],
          isEmpty,
        );
      },
    );

    test('recusar libera novo convite; só o destinatário recusa', () async {
      final req = await json(await invite('c', 'd'));
      expect(
        (await call(
          'POST',
          '/friends/requests/${req['id']}/decline',
          'token-c',
        )).statusCode,
        404,
      );
      final declined = await call(
        'POST',
        '/friends/requests/${req['id']}/decline',
        'token-d',
      );
      expect(declined.statusCode, 200);
      expect((await json(declined))['status'], 'declined');
      expect(
        (await json(await call('GET', '/friends', 'token-c')))['items'],
        isEmpty,
      );
      expect((await invite('d', 'c')).statusCode, 201);
    });

    test(
      'estatísticas por SQL: 30 dias, sequência, exclusão lógica e privacidade',
      () async {
        // Perfis a e b são amigos de novo para ler as estatísticas.
        final req = await json(await invite('a', 'b'));
        await call('POST', '/friends/requests/${req['id']}/accept', 'token-b');
        Future<void> session(
          String profile,
          String when, {
          bool deleted = false,
        }) => db!.execute(
          Sql.named(
            "insert into workout_sessions (profile_id, category, performed_at, duration_seconds, deleted_at) values (@p, 'strength', ${when}, 600, ${deleted ? 'now()' : 'null'})",
          ),
          parameters: {'p': profile},
        );
        // b: hoje, ontem, anteontem (sequência 3), 40 dias atrás (fora dos 30), 1 excluído.
        await session(id('b'), "now() - interval '1 minute'");
        await session(id('b'), "now() - interval '1 day'");
        await session(id('b'), "now() - interval '2 days'");
        await session(id('b'), "now() - interval '40 days'");
        await session(id('b'), "now() - interval '3 days'", deleted: true);
        // a: só há 5 dias, sequência quebrada.
        await session(id('a'), "now() - interval '5 days'");

        final fa = await json(await call('GET', '/friends', 'token-a'));
        final b = (fa['items'] as List).single as Map;
        expect(b['workoutsLast30Days'], 3);
        expect(b['streakDays'], 3);
        expect(b['lastWorkoutAt'], isNotNull);
        expect(b.keys.toSet(), {
          'profileId',
          'displayName',
          'username',
          'workoutsLast30Days',
          'streakDays',
          'lastWorkoutAt',
          'totalScore',
          'stage',
          'achievementsUnlocked',
        });
        expect(b['achievementsUnlocked'], 2); // primeiro treino e sequência 3
        expect((b['stage'] as Map).keys.toSet(), {'label', 'metal', 'number'});
        final me = fa['me'] as Map;
        expect(me['workoutsLast30Days'], 1);
        expect(me['streakDays'], 0);
        expect(me['achievementsUnlocked'], 1);
        // Sem sessões: zeros e lastWorkoutAt nulo.
        final fc = await json(await call('GET', '/friends', 'token-c'));
        expect((fc['me'] as Map)['lastWorkoutAt'], isNull);
        expect((fc['me'] as Map)['workoutsLast30Days'], 0);
        await call('DELETE', '/friends/${id('b')}', 'token-a');
      },
    );

    test('limite de convites pendentes = 409 friend_limit_reached', () async {
      final others = <String>[];
      try {
        final existing =
            (await json(
                  await call('GET', '/friends/requests', 'token-d'),
                ))['items']
                as List;
        for (
          var i = 0;
          i < maxPendingRequestsPerProfile - existing.length;
          i++
        ) {
          final p = await db!.execute(
            Sql.named(
              "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Lote', 20, 170, 60) returning id::text, friend_code",
            ),
            parameters: {'e': 'lim-$i-$suffix@example.test'},
          );
          others.add(p.first[0] as String);
          final r = await call('POST', '/friends/requests', 'token-d', {
            'code': p.first[1],
          });
          expect(r.statusCode, 201, reason: 'convite $i');
        }
        final over = await invite('d', 'a');
        expect(over.statusCode, 409);
        expect((await json(over))['code'], 'friend_limit_reached');
      } finally {
        for (final o in others) {
          await db!.execute(
            Sql.named('delete from app_profiles where id = @id'),
            parameters: {'id': o},
          );
        }
      }
    });

    test(
      'anti-enumeração: 404 idêntico para códigos e convites alheios',
      () async {
        Future<String> body(Response r) async => r.readAsString();
        // Dois códigos válidos e inexistentes: mesmo status e mesmo corpo.
        final m1 = await call('POST', '/friends/requests', 'token-a', {
          'code': 'LB-AAAAAAAA',
        });
        final m2 = await call('POST', '/friends/requests', 'token-a', {
          'code': 'LB-ZZZZZZZZ',
        });
        expect(m1.statusCode, 404);
        expect(m2.statusCode, 404);
        expect(await body(m1), await body(m2));

        // Convite existente de outro par x id inexistente: mesma resposta.
        final req = await json(await invite('a', 'b'));
        const fake = '00000000-0000-0000-0000-000000000000';
        for (final action in ['accept', 'decline']) {
          final other = await call(
            'POST',
            '/friends/requests/${req['id']}/$action',
            'token-c',
          );
          final none = await call(
            'POST',
            '/friends/requests/$fake/$action',
            'token-c',
          );
          expect(other.statusCode, 404);
          expect(none.statusCode, 404);
          expect(await body(other), await body(none), reason: action);
        }
        // Remover amigo inexistente x amizade alheia: mesma resposta.
        await call('POST', '/friends/requests/${req['id']}/accept', 'token-b');
        final foreign = await call('DELETE', '/friends/${id('b')}', 'token-c');
        final none = await call('DELETE', '/friends/$fake', 'token-c');
        expect(foreign.statusCode, 404);
        expect(await body(foreign), await body(none));

        // Dados sensíveis nunca aparecem nas respostas de amigos.
        final responses = [
          await call('GET', '/friends', 'token-a'),
          await call('GET', '/friends', 'token-b'),
          await call('GET', '/friends/requests', 'token-a'),
          await call('GET', '/friends/requests', 'token-b'),
        ];
        for (final r in responses) {
          final raw = (await body(r)).toLowerCase();
          for (final forbidden in [
            '@',
            'example.test',
            'email',
            'height',
            'weight',
            '"age"',
            'lb-',
            'password',
            'token',
          ]) {
            expect(raw.contains(forbidden), isFalse, reason: forbidden);
          }
        }
        expect(jsonEncode(req).toLowerCase(), isNot(contains('@')));
        await call('DELETE', '/friends/${id('b')}', 'token-a');
      },
    );

    test('corpo grande demais = 413 e limite é por perfil', () async {
      final big = await call('POST', '/friends/requests', 'token-a', {
        'code': 'LB-AAAAAAAA',
        'x': 'a' * 5000,
      });
      expect(big.statusCode, 413);
      final limited = FriendRoutes(
        resolveProfile: (r) async =>
            tokens[(r.headers['authorization'] ?? '').replaceFirst(
              'Bearer ',
              '',
            )],
        store: FriendStore(db!),
        limiter: AttemptLimiter(max: 1),
      );
      final lh = _handler(limited);
      Future<int> attempt(String token) async => (await lh(
        Request(
          'POST',
          Uri.parse('http://localhost/friends/requests'),
          headers: {'authorization': 'Bearer $token'},
          body: jsonEncode({'code': 'LB-AAAAAAAA'}),
        ),
      )).statusCode;
      expect(await attempt('token-a'), 404);
      expect(await attempt('token-a'), 429);
      expect(
        await attempt('token-b'),
        404,
        reason: 'outro perfil não é afetado',
      );
    });

    test('rate limit: 429 rate_limited após o máximo de tentativas', () async {
      final limited = FriendRoutes(
        resolveProfile: (r) async => id('c'),
        store: FriendStore(db!),
        limiter: AttemptLimiter(max: 3),
      );
      final lh = _handler(limited);
      Future<int> attempt() async => (await lh(
        Request(
          'POST',
          Uri.parse('http://localhost/friends/requests'),
          body: jsonEncode({'code': 'LB-AAAAAAAA'}),
        ),
      )).statusCode;
      expect(
        [await attempt(), await attempt(), await attempt()],
        [404, 404, 404],
      );
      expect(await attempt(), 429);
    });

    test('constraints: auto-convite, par pendente e ordem da amizade', () async {
      Future<void> bad(String sql) =>
          expectLater(db!.execute(sql), throwsA(isA<ServerException>()));
      await bad(
        "insert into friend_requests (from_profile_id, to_profile_id) values ('${id('a')}', '${id('a')}')",
      );
      await bad(
        "insert into friend_requests (from_profile_id, to_profile_id, status) values ('${id('a')}', '${id('c')}', 'xx')",
      );
      final (lo, hi) = id('a').compareTo(id('c')) < 0
          ? (id('a'), id('c'))
          : (id('c'), id('a'));
      await bad(
        "insert into friendships (profile_a, profile_b) values ('$hi', '$lo')",
      );
      await db!.execute(
        "insert into friend_requests (from_profile_id, to_profile_id) values ('${id('a')}', '${id('c')}')",
      );
      await bad(
        "insert into friend_requests (from_profile_id, to_profile_id) values ('${id('c')}', '${id('a')}')",
      );
      await db.execute(
        "delete from friend_requests where from_profile_id = '${id('a')}' and to_profile_id = '${id('c')}'",
      );
      await bad(
        "update app_profiles set friend_code = 'LB-OOOO1111' where id = '${id('a')}'",
      );
      await bad(
        "update app_profiles set friend_code = '${codes['b']}' where id = '${id('a')}'",
      );
    });

    test('migração 202610100004 é idempotente e preserva códigos', () async {
      final before = await db!.execute(
        Sql.named('select friend_code from app_profiles where id = @id'),
        parameters: {'id': id('a')},
      );
      final file = File('../database/migrations/202610100004_friends.sql');
      for (var i = 0; i < 2; i++) {
        for (final statement in file.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db.execute(statement);
        }
      }
      final after = await db.execute(
        Sql.named('select friend_code from app_profiles where id = @id'),
        parameters: {'id': id('a')},
      );
      expect(after.first[0], before.first[0]);
      final nulls = await db.execute(
        'select count(*) from app_profiles where friend_code is null',
      );
      expect(nulls.first[0], 0);
    });
  });
}
