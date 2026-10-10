import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/chat/chat_store.dart';
import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/http/chat_routes.dart';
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

Handler _handler(ChatRoutes c) =>
    (Router()
          ..get('/conversations', c.list)
          ..post('/conversations', c.create)
          ..get('/conversations/<id>/messages', c.messages)
          ..post('/conversations/<id>/messages', c.send)
          ..post('/conversations/<id>/members', c.addMembers)
          ..delete('/conversations/<id>/members/<profileId>', c.removeMember)
          ..delete('/messages/<id>', c.deleteMessage))
        .call;

Future<void> main() async {
  final url = _databaseUrl();
  Connection? db;
  String? skip = url == null ? 'DATABASE_URL não definido.' : null;
  if (url != null) {
    try {
      db = await Connection.openFromUrl(
        url.contains('?') ? '$url&sslmode=disable' : '$url?sslmode=disable',
      );
      final t = await db.execute("select to_regclass('messages') is not null");
      if (t.first[0] != true) skip = 'Migração 202610100005 não aplicada.';
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('Chat (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final tokens = <String, String>{};
    late Handler h;

    String id(String label) => tokens['token-$label']!;

    Future<void> befriend(String x, String y) async {
      final (a, b) = id(x).compareTo(id(y)) < 0
          ? (id(x), id(y))
          : (id(y), id(x));
      await db!.execute(
        Sql.named(
          'insert into friendships (profile_a, profile_b) values (@a, @b) on conflict do nothing',
        ),
        parameters: {'a': a, 'b': b},
      );
    }

    Future<void> unfriend(String x, String y) async {
      final (a, b) = id(x).compareTo(id(y)) < 0
          ? (id(x), id(y))
          : (id(y), id(x));
      await db!.execute(
        Sql.named(
          'delete from friendships where profile_a = @a and profile_b = @b',
        ),
        parameters: {'a': a, 'b': b},
      );
    }

    setUpAll(() async {
      for (final label in ['a', 'b', 'c', 'd', 'e']) {
        final p = await db!.execute(
          Sql.named(
            "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, @n, 20, 170, 60) returning id::text",
          ),
          parameters: {
            'e': 'ch-$label-$suffix@example.test',
            'n': 'Nome $label',
          },
        );
        tokens['token-$label'] = p.first[0] as String;
      }
      // a é amigo de b, c e d; b é amigo de c; e não é amigo de ninguém.
      await befriend('a', 'b');
      await befriend('a', 'c');
      await befriend('a', 'd');
      await befriend('b', 'c');
      h = _handler(
        ChatRoutes(
          resolveProfile: (r) async =>
              tokens[(r.headers['authorization'] ?? '').replaceFirst(
                'Bearer ',
                '',
              )],
          store: ChatStore(db!),
          limiter: AttemptLimiter(max: 1000),
        ),
      );
    });

    tearDownAll(() async {
      for (final p in tokens.values) {
        await db!.execute(
          Sql.named('delete from conversations where created_by = @id'),
          parameters: {'id': p},
        );
        await db.execute(
          Sql.named('delete from app_profiles where id = @id'),
          parameters: {'id': p},
        );
      }
      await db!.close();
    });

    Future<Response> call(
      String method,
      String path,
      String? who, [
      Object? body,
    ]) async => h(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {if (who != null) 'authorization': 'Bearer token-$who'},
        body: body == null ? null : (body is String ? body : jsonEncode(body)),
      ),
    );
    Future<Map> json(Response r) async => jsonDecode(await r.readAsString());
    Future<Map> direct(String from, String to) async => json(
      await call('POST', '/conversations', from, {
        'kind': 'direct',
        'friendProfileId': id(to),
      }),
    );
    Future<Response> say(String who, String conv, String text) =>
        call('POST', '/conversations/$conv/messages', who, {'body': text});

    test('sem sessão responde 401 em todas as rotas', () async {
      const fake = '00000000-0000-0000-0000-000000000000';
      for (final (m, p) in [
        ('GET', '/conversations'),
        ('POST', '/conversations'),
        ('GET', '/conversations/$fake/messages'),
        ('POST', '/conversations/$fake/messages'),
        ('POST', '/conversations/$fake/members'),
        ('DELETE', '/conversations/$fake/members/$fake'),
        ('DELETE', '/messages/$fake'),
      ]) {
        expect((await call(m, p, null)).statusCode, 401, reason: '$m $p');
        expect((await call(m, p, 'ruim')).statusCode, 401, reason: '$m $p');
      }
    });

    test('direct: só com amigo, única por par, título = nome do outro', () async {
      final r = await call('POST', '/conversations', 'a', {
        'kind': 'direct',
        'friendProfileId': id('b'),
      });
      expect(r.statusCode, 201);
      final conv = await json(r);
      expect(conv['kind'], 'direct');
      expect(conv['title'], 'Nome b');
      expect((conv['members'] as List).map((m) => m['profileId']).toSet(), {
        id('a'),
        id('b'),
      });
      expect(conv['lastMessage'], isNull);
      expect(conv['unreadCount'], 0);

      // Segunda chamada (nos dois sentidos) devolve a mesma, com 200.
      final again = await call('POST', '/conversations', 'a', {
        'kind': 'direct',
        'friendProfileId': id('b'),
      });
      expect(again.statusCode, 200);
      expect((await json(again))['id'], conv['id']);
      final reverse = await call('POST', '/conversations', 'b', {
        'kind': 'direct',
        'friendProfileId': id('a'),
      });
      expect(reverse.statusCode, 200);
      final other = await json(reverse);
      expect(other['id'], conv['id']);
      expect(other['title'], 'Nome a');

      // Não amigo, inexistente: mesma resposta 409; si mesmo / mal formado: 422.
      for (final friend in [id('e'), '00000000-0000-0000-0000-000000000000']) {
        final bad = await call('POST', '/conversations', 'a', {
          'kind': 'direct',
          'friendProfileId': friend,
        });
        expect(bad.statusCode, 409);
        expect((await json(bad))['code'], 'not_friends');
      }
      for (final body in <Object>[
        {'kind': 'direct', 'friendProfileId': id('a')},
        {'kind': 'direct', 'friendProfileId': 'x'},
        {'kind': 'direct'},
        {'kind': 'outro'},
        '{x',
      ]) {
        final bad = await call('POST', '/conversations', 'a', body);
        expect(bad.statusCode, body is String ? 400 : 422, reason: '$body');
      }
    });

    test(
      'mensagens: envio, paginação, unreadCount, lista ordenada e exclusão',
      () async {
        final conv = (await direct('a', 'd'))['id'] as String;
        for (var i = 1; i <= 5; i++) {
          expect((await say('a', conv, '  msg $i  ')).statusCode, 201);
        }
        // d vê 5 não lidas e a última mensagem; a (autor) não vê nenhuma.
        final listD = await json(await call('GET', '/conversations', 'd'));
        final item = (listD['items'] as List).firstWhere(
          (c) => c['id'] == conv,
        );
        expect(item['unreadCount'], 5);
        expect(item['lastMessage']['body'], 'msg 5');
        expect(item['lastMessage']['senderProfileId'], id('a'));
        final listA = await json(await call('GET', '/conversations', 'a'));
        expect(
          (listA['items'] as List).firstWhere(
            (c) => c['id'] == conv,
          )['unreadCount'],
          0,
        );

        // Paginação: mais recentes primeiro, next_before aponta a página seguinte.
        final p1 = await json(
          await call('GET', '/conversations/$conv/messages?limit=2', 'd'),
        );
        expect((p1['items'] as List).map((m) => m['body']), ['msg 5', 'msg 4']);
        expect((p1['items'] as List).first['senderName'], 'Nome a');
        expect(p1['next_before'], isNotNull);
        final p2 = await json(
          await call(
            'GET',
            '/conversations/$conv/messages?limit=2&before=${Uri.encodeQueryComponent(p1['next_before'] as String)}',
            'd',
          ),
        );
        expect((p2['items'] as List).map((m) => m['body']), ['msg 3', 'msg 2']);
        final p3 = await json(
          await call(
            'GET',
            '/conversations/$conv/messages?before=${Uri.encodeQueryComponent(p2['next_before'] as String)}',
            'd',
          ),
        );
        expect((p3['items'] as List).map((m) => m['body']), ['msg 1']);
        expect(p3['next_before'], isNull);

        // Ler zera o contador.
        final after = await json(await call('GET', '/conversations', 'd'));
        expect(
          (after['items'] as List).firstWhere(
            (c) => c['id'] == conv,
          )['unreadCount'],
          0,
        );

        for (final q in ['limit=0', 'limit=101', 'limit=x', 'before=ontem']) {
          expect(
            (await call(
              'GET',
              '/conversations/$conv/messages?$q',
              'd',
            )).statusCode,
            422,
            reason: q,
          );
        }

        // Validação do corpo.
        for (final body in <Object>[
          {},
          {'body': '   '},
          {'body': 5},
          {'body': 'x' * 2001},
        ]) {
          final r = await call(
            'POST',
            '/conversations/$conv/messages',
            'a',
            body,
          );
          expect(r.statusCode, 422, reason: '$body');
          expect((await json(r))['code'], 'validation_failed');
        }
        expect((await say('a', conv, 'x' * 2000)).statusCode, 201);

        // Conversa mais recente primeiro: a de d (mensagem nova) antes da a-b.
        final order = await json(await call('GET', '/conversations', 'a'));
        expect((order['items'] as List).first['id'], conv);

        // Só o autor apaga; some da leitura e do lastMessage.
        final last = (await json(
          await call('GET', '/conversations/$conv/messages?limit=1', 'a'),
        ))['items'][0]['id'];
        expect((await call('DELETE', '/messages/$last', 'd')).statusCode, 404);
        expect((await call('DELETE', '/messages/$last', 'e')).statusCode, 404);
        expect((await call('DELETE', '/messages/$last', 'a')).statusCode, 204);
        expect((await call('DELETE', '/messages/$last', 'a')).statusCode, 404);
        final shown = await json(
          await call('GET', '/conversations/$conv/messages?limit=1', 'a'),
        );
        expect((shown['items'] as List).single['body'], 'msg 5');
      },
    );

    test('404 idêntico para conversa inexistente e de outra pessoa', () async {
      final conv = (await direct('a', 'b'))['id'] as String;
      const ghost = '11111111-1111-1111-1111-111111111111';
      final responses = <String>[];
      for (final target in [conv, ghost, 'nao-uuid']) {
        for (final (m, path, body) in <(String, String, Object?)>[
          ('GET', '/conversations/$target/messages', null),
          ('POST', '/conversations/$target/messages', {'body': 'oi'}),
          (
            'POST',
            '/conversations/$target/members',
            {
              'profileIds': [id('c')],
            },
          ),
          ('DELETE', '/conversations/$target/members/${id('b')}', null),
        ]) {
          final r = await call(m, path, 'e', body);
          expect(r.statusCode, 404, reason: '$m $path');
          responses.add(await r.readAsString());
        }
      }
      expect(responses.toSet(), hasLength(1));
      // Terceiro não lê nada da conversa alheia.
      expect(
        (await json(await call('GET', '/conversations', 'e')))['items'],
        isEmpty,
      );
    });

    test('grupo: criação, autorização de admin, sair e promoção', () async {
      // Só amigos do criador: e não é amigo de a.
      final bad = await call('POST', '/conversations', 'a', {
        'kind': 'group',
        'title': 'Treino',
        'memberProfileIds': [id('b'), id('e')],
      });
      expect(bad.statusCode, 409);
      expect((await json(bad))['code'], 'not_friends');
      for (final body in <Object>[
        {
          'kind': 'group',
          'title': 'x',
          'memberProfileIds': [id('b')],
        },
        {'kind': 'group', 'title': 'Ok', 'memberProfileIds': []},
        {
          'kind': 'group',
          'title': 'Ok',
          'memberProfileIds': [id('a')],
        },
        {
          'kind': 'group',
          'title': 'Ok',
          'memberProfileIds': ['x'],
        },
        {'kind': 'group', 'title': 'Ok'},
      ]) {
        expect(
          (await call('POST', '/conversations', 'a', body)).statusCode,
          422,
          reason: '$body',
        );
      }

      final r = await call('POST', '/conversations', 'a', {
        'kind': 'group',
        'title': ' Treino ',
        'memberProfileIds': [id('b'), id('c'), id('b')],
      });
      expect(r.statusCode, 201);
      final g = await json(r);
      final gid = g['id'] as String;
      expect(g['title'], 'Treino');
      expect((g['members'] as List), hasLength(3));
      expect((g['members'] as List).first.keys.toSet(), {
        'profileId',
        'displayName',
      });

      expect((await say('b', gid, 'oi grupo')).statusCode, 201);
      expect((await say('e', gid, 'intruso')).statusCode, 404);

      // Não-admin não adiciona nem remove outros; admin só adiciona amigos dele.
      final nonAdmin = await call('POST', '/conversations/$gid/members', 'b', {
        'profileIds': [id('d')],
      });
      expect(nonAdmin.statusCode, 403);
      expect(
        (await call(
          'DELETE',
          '/conversations/$gid/members/${id('c')}',
          'b',
        )).statusCode,
        403,
      );
      final stranger = await call('POST', '/conversations/$gid/members', 'a', {
        'profileIds': [id('e')],
      });
      expect(stranger.statusCode, 409);
      expect((await json(stranger))['code'], 'not_friends');

      final added = await call('POST', '/conversations/$gid/members', 'a', {
        'profileIds': [id('d'), id('b')],
      });
      expect(added.statusCode, 200);
      expect(((await json(added))['members'] as List), hasLength(4));
      expect((await say('d', gid, 'cheguei')).statusCode, 201);

      // Admin remove outro membro; removido perde acesso (404).
      expect(
        (await call(
          'DELETE',
          '/conversations/$gid/members/${id('d')}',
          'a',
        )).statusCode,
        204,
      );
      expect((await say('d', gid, 'ainda?')).statusCode, 404);
      expect(
        (await call(
          'DELETE',
          '/conversations/$gid/members/${id('d')}',
          'a',
        )).statusCode,
        404,
      );

      // Membro sai sozinho; admin sai e o mais antigo restante vira admin.
      expect(
        (await call(
          'DELETE',
          '/conversations/$gid/members/${id('c')}',
          'c',
        )).statusCode,
        204,
      );
      expect(
        (await call(
          'DELETE',
          '/conversations/$gid/members/${id('a')}',
          'a',
        )).statusCode,
        204,
      );
      final roles = await db!.execute(
        Sql.named(
          "select role from conversation_members where conversation_id = @c and profile_id = @p",
        ),
        parameters: {'c': gid, 'p': id('b')},
      );
      expect(roles.first[0], 'admin');
      // b (novo admin) é amigo de c: consegue readicionar.
      expect(
        (await call('POST', '/conversations/$gid/members', 'b', {
          'profileIds': [id('c')],
        })).statusCode,
        200,
      );
    });

    test('grupo: limite de 20 membros e última saída apaga a conversa', () async {
      final extras = <String>[];
      try {
        for (var i = 0; i < 19; i++) {
          final p = await db!.execute(
            Sql.named(
              "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Extra', 20, 170, 60) returning id::text",
            ),
            parameters: {'e': 'chx-$i-$suffix@example.test'},
          );
          extras.add(p.first[0] as String);
          final (lo, hi) = id('a').compareTo(extras[i]) < 0
              ? (id('a'), extras[i])
              : (extras[i], id('a'));
          await db.execute(
            Sql.named(
              'insert into friendships (profile_a, profile_b) values (@a, @b)',
            ),
            parameters: {'a': lo, 'b': hi},
          );
        }
        final full = await call('POST', '/conversations', 'a', {
          'kind': 'group',
          'title': 'Lotado',
          'memberProfileIds': extras,
        });
        expect(full.statusCode, 201);
        final gid = (await json(full))['id'] as String;
        final over = await call('POST', '/conversations/$gid/members', 'a', {
          'profileIds': [id('b')],
        });
        expect(over.statusCode, 409);
        expect((await json(over))['code'], 'member_limit_reached');
        final tooMany = await call('POST', '/conversations', 'a', {
          'kind': 'group',
          'title': 'Demais',
          'memberProfileIds': [...extras, id('b')],
        });
        expect(tooMany.statusCode, 422);
      } finally {
        for (final e in extras) {
          await db!.execute(
            Sql.named('delete from app_profiles where id = @id'),
            parameters: {'id': e},
          );
        }
      }

      // Último membro sai: conversa removida.
      final solo = await json(
        await call('POST', '/conversations', 'a', {
          'kind': 'group',
          'title': 'Sozinho',
          'memberProfileIds': [id('b')],
        }),
      );
      final sid = solo['id'] as String;
      await call('DELETE', '/conversations/$sid/members/${id('b')}', 'b');
      await call('DELETE', '/conversations/$sid/members/${id('a')}', 'a');
      final gone = await db!.execute(
        Sql.named('select 1 from conversations where id = @c'),
        parameters: {'c': sid},
      );
      expect(gone, isEmpty);
    });

    test('direct não aceita membros; sair dela é 409', () async {
      final conv = (await direct('a', 'c'))['id'] as String;
      expect(
        (await call('POST', '/conversations/$conv/members', 'a', {
          'profileIds': [id('d')],
        })).statusCode,
        409,
      );
      final leave = await call(
        'DELETE',
        '/conversations/$conv/members/${id('a')}',
        'a',
      );
      expect(leave.statusCode, 409);
      expect((await json(leave))['code'], 'direct_conversation');
    });

    test(
      'após desfazer a amizade: direct legível, sem novas mensagens (409 not_friends)',
      () async {
        await befriend('c', 'd');
        final conv = (await direct('c', 'd'))['id'] as String;
        expect((await say('c', conv, 'antes')).statusCode, 201);
        await unfriend('c', 'd');
        final blocked = await say('d', conv, 'depois');
        expect(blocked.statusCode, 409);
        expect((await json(blocked))['code'], 'not_friends');
        expect((await say('c', conv, 'depois')).statusCode, 409);
        final read = await json(
          await call('GET', '/conversations/$conv/messages', 'd'),
        );
        expect((read['items'] as List).single['body'], 'antes');
        expect(
          ((await json(await call('GET', '/conversations', 'd')))['items']
                  as List)
              .any((c) => c['id'] == conv),
          isTrue,
        );
        // Nova conversa direta não pode ser aberta enquanto não são amigos.
        expect(
          (await call('POST', '/conversations', 'c', {
            'kind': 'direct',
            'friendProfileId': id('d'),
          })).statusCode,
          409,
        );
      },
    );

    test(
      'privacidade: respostas nunca trazem e-mail nem dados de saúde',
      () async {
        final created = await call('POST', '/conversations', 'a', {
          'kind': 'group',
          'title': 'Privacidade',
          'memberProfileIds': [id('b'), id('c')],
        });
        expect(created.statusCode, 201);
        final raws = <String>[await created.readAsString()];
        final group = jsonDecode(raws.first) as Map;
        final conv = group['id'] as String;
        raws.add(await (await say('a', conv, 'olá')).readAsString());
        raws.add(
          await (await call('GET', '/conversations', 'b')).readAsString(),
        );
        raws.add(
          await (await call(
            'GET',
            '/conversations/$conv/messages',
            'c',
          )).readAsString(),
        );
        raws.add(
          await (await call('POST', '/conversations/$conv/members', 'a', {
            'profileIds': [id('d')],
          })).readAsString(),
        );
        for (final raw in raws) {
          final lower = raw.toLowerCase();
          for (final forbidden in [
            '@',
            'example.test',
            'email',
            'height',
            'weight',
            '"age"',
            'password',
            'friend_code',
            'lb-',
          ]) {
            expect(lower.contains(forbidden), isFalse, reason: forbidden);
          }
        }
      },
    );

    test('corpo gigante = 413 e texto é devolvido sem interpretação', () async {
      final conv = (await direct('a', 'b'))['id'] as String;
      final huge = await call('POST', '/conversations/$conv/messages', 'a', {
        'body': 'x',
        'pad': 'y' * (17 * 1024),
      });
      expect(huge.statusCode, 413);
      expect((await json(huge))['code'], 'payload_too_large');
      final hugeCreate = await call('POST', '/conversations', 'a', {
        'kind': 'group',
        'title': 'Grande',
        'memberProfileIds': [id('b')],
        'pad': 'y' * (17 * 1024),
      });
      expect(hugeCreate.statusCode, 413);

      // Mensagem com HTML é guardada e devolvida como texto puro em JSON.
      const html = '<script>alert(1)</script> & <b>x</b>';
      final sent = await say('a', conv, html);
      expect(sent.statusCode, 201);
      expect(sent.headers['content-type'], contains('application/json'));
      expect((await json(sent))['body'], html);
    });

    test('não-membro: 404 idêntico também ao apagar mensagem alheia', () async {
      final conv = (await direct('a', 'b'))['id'] as String;
      final msg = await json(await say('a', conv, 'privada'));
      const ghost = '22222222-2222-2222-2222-222222222222';
      final foreign = await call('DELETE', '/messages/${msg['id']}', 'e');
      final none = await call('DELETE', '/messages/$ghost', 'e');
      expect(foreign.statusCode, 404);
      expect(await foreign.readAsString(), await none.readAsString());
      // E de fato continua existindo para os membros.
      final still = await json(
        await call('GET', '/conversations/$conv/messages?limit=1', 'b'),
      );
      expect((still['items'] as List).single['body'], 'privada');
    });

    test('rate limit: 429 rate_limited após 30 mensagens por minuto', () async {
      final limited = _handler(
        ChatRoutes(resolveProfile: (r) async => id('b'), store: ChatStore(db!)),
      );
      final conv = (await direct('a', 'b'))['id'] as String;
      Future<int> send() async => (await limited(
        Request(
          'POST',
          Uri.parse('http://localhost/conversations/$conv/messages'),
          body: jsonEncode({'body': 'spam'}),
        ),
      )).statusCode;
      for (var i = 0; i < 30; i++) {
        expect(await send(), 201, reason: 'mensagem $i');
      }
      expect(await send(), 429);
    });

    test('constraints do banco e migration idempotente', () async {
      Future<void> bad(String sql) =>
          expectLater(db!.execute(sql), throwsA(isA<ServerException>()));
      await bad(
        "insert into conversations (kind, title) values ('group', 'x')",
      );
      await bad(
        "insert into conversations (kind, title, direct_key) values ('group', 'Ok ok', 'k')",
      );
      await bad(
        "insert into conversations (kind, direct_key) values ('direct', null)",
      );
      await bad(
        "insert into conversations (kind, title, direct_key) values ('direct', 'não', 'k2')",
      );
      await bad(
        "insert into conversations (kind, title) values ('outro', 'Ok ok')",
      );
      final conv = (await direct('a', 'b'))['id'];
      await bad(
        "insert into messages (conversation_id, sender_profile_id, body) values ('$conv', '${id('a')}', '   ')",
      );
      await bad(
        "insert into messages (conversation_id, sender_profile_id, body) values ('$conv', '${id('a')}', '${'x' * 2001}')",
      );
      await bad(
        "insert into conversation_members (conversation_id, profile_id) values ('$conv', '${id('a')}')",
      );

      final before = await db!.execute('select count(*) from messages');
      final file = File('../database/migrations/202610100005_chat.sql');
      for (var i = 0; i < 2; i++) {
        for (final statement in file.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db.execute(statement);
        }
      }
      final after = await db.execute('select count(*) from messages');
      expect(after.first[0], before.first[0]);
    });
  });
}
