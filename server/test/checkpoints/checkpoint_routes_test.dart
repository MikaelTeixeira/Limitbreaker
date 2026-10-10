import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/checkpoints/checkpoint_store.dart';
import 'package:limit_breaker_local_api/http/checkpoint_routes.dart';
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

Handler _handler(CheckpointStore store, Map<String, String> tokens) {
  final routes = CheckpointRoutes(
    resolveProfile: (r) async =>
        tokens[(r.headers['authorization'] ?? '').replaceFirst('Bearer ', '')],
    store: store,
  );
  return (Router()
        ..get('/checkpoints', routes.list)
        ..post('/checkpoints', routes.create)
        ..patch('/checkpoints/<id>', routes.update)
        ..delete('/checkpoints/<id>', routes.delete))
      .call;
}

/// Store em memória só para exercitar a validação HTTP.
class _MemoryStore implements CheckpointStore {
  final items = <String, Checkpoint>{};

  @override
  Future<List<Checkpoint>> list(String profileId) async =>
      items.values.toList();

  @override
  Future<Checkpoint> create(
    String profileId,
    String title,
    double targetValue,
    String? unit,
  ) async {
    if (items.length >= maxCheckpointsPerProfile) {
      throw const CheckpointLimitReached();
    }
    final n = items.length.toString().padLeft(12, '0');
    final id = '00000000-0000-0000-0000-$n';
    return items[id] = Checkpoint(
      id: id,
      title: title,
      unit: unit,
      targetValue: targetValue,
      currentValue: 0,
      completedAt: null,
      createdAt: DateTime.utc(2026, 10, 10),
    );
  }

  @override
  Future<Checkpoint?> update(
    String profileId,
    String id,
    CheckpointPatch patch,
  ) async => items[id];

  @override
  Future<bool> delete(String profileId, String id) async =>
      items.remove(id) != null;
}

Future<Response> _call(
  Handler h,
  String method,
  String path, {
  String? token,
  Object? body,
}) async => h(
  Request(
    method,
    Uri.parse('http://localhost$path'),
    headers: {if (token != null) 'authorization': 'Bearer $token'},
    body: body == null ? null : (body is String ? body : jsonEncode(body)),
  ),
);

Future<Map> _json(Response r) async => jsonDecode(await r.readAsString());

Future<void> main() async {
  group('validação HTTP', () {
    late _MemoryStore store;
    late Handler h;
    setUp(() {
      store = _MemoryStore();
      h = _handler(store, {'t': 'profile-a'});
    });

    test('sem sessão responde 401 em todas as rotas', () async {
      for (final (m, p) in [
        ('GET', '/checkpoints'),
        ('POST', '/checkpoints'),
        ('PATCH', '/checkpoints/x'),
        ('DELETE', '/checkpoints/x'),
      ]) {
        expect((await _call(h, m, p)).statusCode, 401, reason: '$m $p');
        expect((await _call(h, m, p, token: 'ruim')).statusCode, 401);
      }
    });

    test('JSON inválido = 400', () async {
      final r = await _call(h, 'POST', '/checkpoints', token: 't', body: '{x');
      expect(r.statusCode, 400);
    });

    test('POST inválido = 422 com fields', () async {
      for (final body in <Map<String, Object?>>[
        {'title': 'a', 'targetValue': 1},
        {'title': 'ok', 'targetValue': 0},
        {'title': 'ok', 'targetValue': -3},
        {'title': 'ok', 'targetValue': '5'},
        {'title': 'ok', 'targetValue': 1, 'unit': 'x' * 21},
        {'title': 'x' * 81, 'targetValue': 1},
        {'title': 'ok', 'targetValue': 1e12},
        {},
      ]) {
        final r = await _call(
          h,
          'POST',
          '/checkpoints',
          token: 't',
          body: body,
        );
        expect(r.statusCode, 422, reason: '$body');
        final j = await _json(r);
        expect(j['code'], 'validation_failed');
        expect(j['fields'], isA<Map>());
      }
    });

    test('POST válido = 201 com o contrato', () async {
      final r = await _call(
        h,
        'POST',
        '/checkpoints',
        token: 't',
        body: {'title': '  Supino 100  ', 'targetValue': 100, 'unit': 'kg'},
      );
      expect(r.statusCode, 201);
      final j = await _json(r);
      expect(j.keys.toSet(), {
        'id',
        'title',
        'unit',
        'targetValue',
        'currentValue',
        'completedAt',
        'createdAt',
      });
      expect(j['title'], 'Supino 100');
      expect(j['completedAt'], isNull);
    });

    test('limite de 50 = 409 checkpoint_limit_reached', () async {
      for (var i = 0; i < maxCheckpointsPerProfile; i++) {
        await store.create('p', 'Meta $i', 1, null);
      }
      final r = await _call(
        h,
        'POST',
        '/checkpoints',
        token: 't',
        body: {'title': 'Mais uma', 'targetValue': 1},
      );
      expect(r.statusCode, 409);
      expect((await _json(r))['code'], 'checkpoint_limit_reached');
    });

    test('PATCH inválido = 422; id fora do formato = 404', () async {
      const id = '00000000-0000-0000-0000-000000000000';
      for (final body in <Map<String, Object?>>[
        {},
        {'currentValue': -1},
        {'targetValue': 0},
        {'title': 'a'},
        {'unit': 5},
      ]) {
        final r = await _call(
          h,
          'PATCH',
          '/checkpoints/$id',
          token: 't',
          body: body,
        );
        expect(r.statusCode, 422, reason: '$body');
      }
      final patch = await _call(
        h,
        'PATCH',
        '/checkpoints/nao-uuid',
        token: 't',
        body: {'currentValue': 1},
      );
      expect(patch.statusCode, 404);
      final del = await _call(h, 'DELETE', '/checkpoints/nao-uuid', token: 't');
      expect(del.statusCode, 404);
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
        "select to_regclass('checkpoints') is not null",
      );
      if (t.first[0] != true) skip = 'Migração 202610100003 não aplicada.';
    } catch (_) {
      skip = 'PostgreSQL local indisponível.';
    }
  }

  group('PostgresCheckpointStore (PostgreSQL real)', skip: skip, () {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final tokens = <String, String>{};
    late Handler h;

    setUpAll(() async {
      for (final label in ['a', 'b']) {
        final p = await db!.execute(
          Sql.named(
            "insert into app_profiles (email, display_name, age, height_cm, weight_kg) values (@e, 'Teste', 20, 170, 60) returning id::text",
          ),
          parameters: {'e': 'cp-$label-$suffix@example.test'},
        );
        tokens['token-$label'] = p.first[0] as String;
      }
      h = _handler(PostgresCheckpointStore(db!), tokens);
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

    Future<Map> create(
      String token,
      String title,
      num target, [
      String? unit,
    ]) async {
      final r = await _call(
        h,
        'POST',
        '/checkpoints',
        token: token,
        body: {
          'title': title,
          'targetValue': target,
          if (unit != null) 'unit': unit,
        },
      );
      expect(r.statusCode, 201);
      return _json(r);
    }

    Future<Map> patch(String id, Map<String, Object?> body) async => _json(
      await _call(h, 'PATCH', '/checkpoints/$id', token: 'token-a', body: body),
    );

    test('ciclo: criar, listar, concluir, reabrir, apagar', () async {
      final first = await create('token-a', 'Primeiro', 100, 'kg');
      final second = await create('token-a', 'Segundo', 10);
      expect(first['unit'], 'kg');
      expect(second['unit'], isNull);
      expect(second['currentValue'], 0);

      final list = await _json(
        await _call(h, 'GET', '/checkpoints', token: 'token-a'),
      );
      expect((list['items'] as List).map((e) => e['title']), [
        'Segundo',
        'Primeiro',
      ]);

      final id = first['id'] as String;
      var r = await patch(id, {'currentValue': 60.5});
      expect(r['currentValue'], 60.5);
      expect(r['completedAt'], isNull);

      r = await patch(id, {'currentValue': 100});
      expect(r['completedAt'], isNotNull);
      final stamp = r['completedAt'];

      r = await patch(id, {'currentValue': 120});
      expect(r['completedAt'], stamp, reason: 'não renova ao seguir concluído');

      r = await patch(id, {'targetValue': 200});
      expect(r['completedAt'], isNull, reason: 'meta maior reabre');
      expect(r['title'], 'Primeiro');

      r = await patch(id, {'unit': null, 'title': 'Renomeado'});
      expect(r['unit'], isNull);
      expect(r['title'], 'Renomeado');

      final del = await _call(
        h,
        'DELETE',
        '/checkpoints/$id',
        token: 'token-a',
      );
      expect(del.statusCode, 204);
      final again = await _call(
        h,
        'DELETE',
        '/checkpoints/$id',
        token: 'token-a',
      );
      expect(again.statusCode, 404);
    });

    test('unit vazio vira null e PATCH sem unit mantém o valor', () async {
      for (final blank in ['', '   ']) {
        final blankUnit = await create('token-a', 'Sem unidade', 3, blank);
        expect(blankUnit['unit'], isNull, reason: 'unit "$blank"');
      }
      final kept = await create('token-a', 'Com unidade', 3, 'kg');
      final r = await patch(kept['id'] as String, {'currentValue': 1});
      expect(r['unit'], 'kg');
      final cleared = await patch(kept['id'] as String, {'unit': ''});
      expect(cleared['unit'], isNull);
    });

    test('isolamento entre perfis', () async {
      final mine = await create('token-a', 'Só meu', 5);
      final id = mine['id'] as String;
      final patchB = await _call(
        h,
        'PATCH',
        '/checkpoints/$id',
        token: 'token-b',
        body: {'currentValue': 1},
      );
      expect(patchB.statusCode, 404);
      final delB = await _call(
        h,
        'DELETE',
        '/checkpoints/$id',
        token: 'token-b',
      );
      expect(delB.statusCode, 404);
      final listB = await _json(
        await _call(h, 'GET', '/checkpoints', token: 'token-b'),
      );
      expect(listB['items'], isEmpty);
      final listA = await _json(
        await _call(h, 'GET', '/checkpoints', token: 'token-a'),
      );
      expect((listA['items'] as List).any((e) => e['id'] == id), isTrue);
    });

    test('limite de 50 por perfil no banco real', () async {
      for (var i = 0; i < maxCheckpointsPerProfile; i++) {
        await create('token-b', 'Lote $i', 1);
      }
      final r = await _call(
        h,
        'POST',
        '/checkpoints',
        token: 'token-b',
        body: {'title': 'Extra', 'targetValue': 1},
      );
      expect(r.statusCode, 409);
      final n = await db!.execute(
        Sql.named(
          'select count(*)::int from checkpoints where profile_id = @p',
        ),
        parameters: {'p': tokens['token-b']},
      );
      expect(n.first[0], maxCheckpointsPerProfile);
    });

    test('constraints do banco rejeitam valores inválidos', () async {
      final p = tokens['token-a']!;
      for (final values in ["'x', 1", "'ok', 0", "'ok', -1"]) {
        await expectLater(
          db!.execute(
            "insert into checkpoints (profile_id, title, target_value) values ('$p', $values)",
          ),
          throwsA(isA<ServerException>()),
          reason: values,
        );
      }
    });

    test('migração 202610100003 é idempotente', () async {
      final file = File('../database/migrations/202610100003_checkpoints.sql');
      for (var i = 0; i < 2; i++) {
        for (final statement in file.readAsStringSync().split(';')) {
          if (statement.trim().isNotEmpty) await db!.execute(statement);
        }
      }
      final t = await db!.execute(
        "select to_regclass('checkpoints') is not null",
      );
      expect(t.first[0], true);
    });
  });
}
