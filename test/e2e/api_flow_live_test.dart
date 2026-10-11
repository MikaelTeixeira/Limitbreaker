import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Fluxo ponta a ponta contra a API REAL em 127.0.0.1:8080 (grava no banco).
/// Pula sozinho se a API não responder. Contas criadas são removidas no fim.
const _base = 'http://127.0.0.1:8080';
const _password = 'Qa!Teste#2026x';

class _Api {
  _Api(this.name);
  final String name;
  String token = '';
  String profileId = '';

  Future<http.Response> call(
    String method,
    String path, {
    Object? body,
    bool auth = true,
  }) async {
    final request = http.Request(method, Uri.parse('$_base$path'));
    request.headers['content-type'] = 'application/json';
    if (auth && token.isNotEmpty) {
      request.headers['authorization'] = 'Bearer $token';
    }
    if (body != null) request.body = jsonEncode(body);
    return http.Response.fromStream(await request.send());
  }

  Future<Map<String, dynamic>> ok(
    String method,
    String path, {
    Object? body,
    int status = 200,
  }) async {
    final res = await call(method, path, body: body);
    expect(res.statusCode, status, reason: '$method $path -> ${res.body}');
    return res.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(res.body) as Map<String, dynamic>;
  }
}

Map<String, Object?> _onboarding() => {
  'goal': 'gain_muscle',
  'profile': {'age': 30, 'heightCm': 175, 'weightKg': 75},
  'sports': ['strength', 'running', 'cycling'],
  'health': {
    'activityBaseline': 'active',
    'requiresGentleTraining': false,
    'trainingProfile': 1,
    'personal': [
      for (final id in [
        'parq_heart',
        'parq_chest_activity',
        'parq_chest_rest',
        'parq_dizziness',
        'parq_joint',
        'parq_medication',
        'parq_chronic',
        'parq_other',
      ])
        {'questionId': id, 'status': 'no_problem'},
    ],
    'family': [
      {'questionId': 'family_none', 'status': 'no_problem'},
    ],
    'limitations': <Object>[],
  },
  'performance': {
    'experience': '2y5y',
    'frequency': '4',
    'bench_ratio': '75_100',
    'squat_ratio': '75_125',
    'run_pace': '6_7',
  },
  'consent': {'accepted': true, 'version': 'qa-1'},
};

Future<void> _signUp(_Api u, String stamp) async {
  final id = 'teste_${u.name}_$stamp';
  final reg = await http.post(
    Uri.parse('$_base/auth/register'),
    headers: {'content-type': 'application/json'},
    body: jsonEncode({
      'username': id,
      'email': '$id@example.com',
      'displayName': 'Teste ${u.name}',
      'password': _password,
      'age': 30,
      'heightCm': 175,
      'weightKg': 75,
    }),
  );
  expect(reg.statusCode, 201, reason: reg.body);
  final login = await http.post(
    Uri.parse('$_base/auth/login'),
    headers: {'content-type': 'application/json'},
    body: jsonEncode({'identifier': id, 'password': _password}),
  );
  expect(login.statusCode, 200, reason: login.body);
  u.token = (jsonDecode(login.body) as Map)['token'] as String;
  final me = await u.ok('GET', '/me');
  u.profileId = me['id'] as String;
  // ignore: avoid_print
  print('Usuário criado: $id');
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch.toString();
  final a = _Api('a');
  final b = _Api('b');
  final c = _Api('c');
  String? skipReason;

  setUpAll(() async {
    HttpOverrides.global = null;
    try {
      final res = await http
          .get(Uri.parse('$_base/health'))
          .timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) skipReason = 'API respondeu ${res.statusCode}';
    } catch (_) {
      skipReason = 'API local em $_base não respondeu';
    }
  });

  tearDownAll(() async {
    if (skipReason != null) return;
    for (final user in [a, b, c]) {
      if (user.token.isEmpty) continue;
      final response = await user.call(
        'DELETE',
        '/me',
        body: {'password': _password},
      );
      expect(
        response.statusCode,
        204,
        reason: 'Falha ao limpar conta ${user.name}',
      );
    }
  });

  void live(String name, Future<void> Function() body) {
    test(name, () async {
      if (skipReason != null) {
        markTestSkipped(skipReason!);
        return;
      }
      await body();
    });
  }

  late String routineId;
  late String requestId;
  late String directId;

  live('1. registro, login e onboarding de A e B', () async {
    await _signUp(a, stamp);
    await _signUp(b, stamp);
    await _signUp(c, stamp);
    for (final u in [a, b]) {
      await u.ok('PUT', '/me/onboarding', body: _onboarding());
      final got = await u.ok('GET', '/me/onboarding');
      expect(got.toString(), contains('experience'));
      expect(got.toString(), contains('bench_ratio'));
    }
  });

  live('2. treino, rotina, weekdays e /routines/today', () async {
    final workout = await a.ok(
      'POST',
      '/workouts',
      status: 201,
      body: {
        'category': 'strength',
        'durationSeconds': 3000,
        'exercises': [
          {
            'name': 'Supino reto',
            'muscleGroup': 'Peito',
            'sets': [
              {'repetitions': 10, 'loadKg': 60},
              {'repetitions': 8, 'loadKg': 70},
            ],
          },
        ],
      },
    );
    final routine = await a.ok(
      'POST',
      '/routines/from-workout/${workout['id']}',
      status: 201,
      body: {'name': 'Rotina QA'},
    );
    routineId = routine['id'] as String;
    final patched = await a.ok(
      'PATCH',
      '/routines/$routineId',
      body: {
        'weekdays': [1, 3],
      },
    );
    expect(patched['weekdays'], [1, 3]);
    final monday = await a.ok('GET', '/routines/today?weekday=1');
    expect((monday['items'] as List).map((r) => (r as Map)['id']), [routineId]);
    final tuesday = await a.ok('GET', '/routines/today?weekday=2');
    expect(tuesday['items'], isEmpty);
    final bad = await a.call('GET', '/routines/today?weekday=9');
    expect(bad.statusCode, 422);
  });

  live('3. checkpoint: criar, atualizar até completar, excluir', () async {
    final created = await a.ok(
      'POST',
      '/checkpoints',
      status: 201,
      body: {'title': 'Supino 100', 'targetValue': 100, 'unit': 'kg'},
    );
    final id = created['id'] as String;
    expect(created['completedAt'], isNull);
    final half = await a.ok(
      'PATCH',
      '/checkpoints/$id',
      body: {'currentValue': 50},
    );
    expect(half['currentValue'], 50);
    expect(half['completedAt'], isNull);
    final done = await a.ok(
      'PATCH',
      '/checkpoints/$id',
      body: {'currentValue': 100},
    );
    expect(done['completedAt'], isNotNull);
    expect((await a.call('DELETE', '/checkpoints/$id')).statusCode, 204);
    expect((await a.call('DELETE', '/checkpoints/$id')).statusCode, 404);
    final list = await a.ok('GET', '/checkpoints');
    expect(
      (list['items'] as List).where((e) => (e as Map)['id'] == id),
      isEmpty,
    );
  });

  live('4. amigos: código, convite, aceite, lista', () async {
    final code = (await a.ok('GET', '/me/friend-code'))['code'] as String;
    expect(code, isNotEmpty);
    await b.ok('POST', '/friends/requests', status: 201, body: {'code': code});
    final pending = await a.ok('GET', '/friends/requests');
    final received = (pending['items'] as List)
        .cast<Map<String, dynamic>>()
        .where((r) => r['direction'] == 'received' && r['status'] == 'pending');
    expect(received, hasLength(1));
    requestId = received.first['id'] as String;
    await a.ok('POST', '/friends/requests/$requestId/accept');
    for (final (u, other) in [(a, b), (b, a)]) {
      final friends = await u.ok('GET', '/friends');
      expect((friends['me'] as Map)['profileId'], u.profileId);
      expect(
        (friends['items'] as List).map((f) => (f as Map)['profileId']),
        contains(other.profileId),
      );
    }
  });

  live('5. chat direto, grupo, unreadCount e leitura', () async {
    final direct = await a.ok(
      'POST',
      '/conversations',
      status: 201,
      body: {'kind': 'direct', 'friendProfileId': b.profileId},
    );
    directId = direct['id'] as String;
    await a.ok(
      'POST',
      '/conversations/$directId/messages',
      status: 201,
      body: {'body': 'oi B'},
    );
    await b.ok(
      'POST',
      '/conversations/$directId/messages',
      status: 201,
      body: {'body': 'oi A'},
    );
    final aMsgs = await a.ok('GET', '/conversations/$directId/messages');
    expect(
      (aMsgs['items'] as List).map((m) => (m as Map)['body']),
      containsAll(['oi B', 'oi A']),
    );

    final group = await a.ok(
      'POST',
      '/conversations',
      status: 201,
      body: {
        'kind': 'group',
        'title': 'Grupo QA',
        'memberProfileIds': [b.profileId],
      },
    );
    final groupId = group['id'] as String;
    await a.ok(
      'POST',
      '/conversations/$groupId/messages',
      status: 201,
      body: {'body': 'msg do grupo'},
    );
    final list = await b.ok('GET', '/conversations');
    final entry = (list['items'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['id'] == groupId);
    expect(entry['unreadCount'], greaterThanOrEqualTo(1));
    final read = await b.ok('GET', '/conversations/$groupId/messages');
    expect(
      (read['items'] as List).map((m) => (m as Map)['body']),
      contains('msg do grupo'),
    );
    final after = await b.ok('GET', '/conversations');
    final entryAfter = (after['items'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['id'] == groupId);
    expect(entryAfter['unreadCount'], 0);
  });

  live('6. falhas esperadas: 401, 404 alheio, não amigo', () async {
    final noToken = await a.call('GET', '/me', auth: false);
    expect(noToken.statusCode, 401);
    expect((await a.call('GET', '/friends', auth: false)).statusCode, 401);
    expect(
      (await c.call('GET', '/conversations/$directId/messages')).statusCode,
      404,
    );
    expect(
      (await c.call(
        'POST',
        '/conversations/$directId/messages',
        body: {'body': 'intruso'},
      )).statusCode,
      404,
    );
    final stranger = await c.call(
      'POST',
      '/conversations',
      body: {'kind': 'direct', 'friendProfileId': a.profileId},
    );
    expect(stranger.statusCode, 409, reason: stranger.body);
    expect(jsonDecode(stranger.body)['code'], 'not_friends');
  });

  live('7. limpeza: remove amizade e rotina', () async {
    expect((await a.call('DELETE', '/friends/${b.profileId}')).statusCode, 204);
    expect((await a.call('DELETE', '/routines/$routineId')).statusCode, 204);
  });
}
