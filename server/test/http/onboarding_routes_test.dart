import 'dart:convert';

import 'package:limit_breaker_local_api/http/onboarding_routes.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_data.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_store.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_validator.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

class _MemoryStore implements OnboardingStore {
  final saved = <String, OnboardingData>{};

  @override
  Future<OnboardingData?> find(String profileId) async => saved[profileId];

  @override
  Future<OnboardingData> save(String profileId, OnboardingData data) async =>
      saved[profileId] = data;
}

Map<String, Object?> _payload({int trainingProfile = 1, bool gentle = false}) =>
    {
      'goal': 'gain_muscle',
      'profile': {'age': 30, 'heightCm': 175, 'weightKg': 72.5},
      'sports': ['running', 'strength', 'cycling'],
      'health': {
        'activityBaseline': 'active',
        'requiresGentleTraining': gentle,
        'trainingProfile': trainingProfile,
        'personal': [
          {'questionId': 'heart', 'status': 'no_problem'},
          {
            'questionId': 'knee',
            'status': 'reported',
            'description': 'Dor ao agachar',
          },
        ],
        'family': [],
      },
      'consent': {'accepted': true, 'version': '2026-08'},
    };

void main() {
  late _MemoryStore store;
  late Handler handler;

  setUp(() {
    store = _MemoryStore();
    final routes = OnboardingRoutes(
      resolveProfile: (request) async {
        final auth = request.headers['authorization'];
        return switch (auth) {
          'Bearer token-a' => 'profile-a',
          'Bearer token-b' => 'profile-b',
          _ => null,
        };
      },
      store: store,
    );
    final router = Router()
      ..get('/me/onboarding', routes.get)
      ..put('/me/onboarding', routes.put)
      ..get('/me/workout-suggestions', routes.suggestions);
    handler = router.call;
  });

  Future<Response> call(
    String method,
    String path, {
    String? token,
    Object? body,
    String? rawBody,
  }) async => handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {if (token != null) 'authorization': 'Bearer $token'},
      body: rawBody ?? (body == null ? null : jsonEncode(body)),
    ),
  );

  test(
    'rejeita acesso sem token ou com token inválido nas três rotas',
    () async {
      for (final (method, path) in [
        ('GET', '/me/onboarding'),
        ('PUT', '/me/onboarding'),
        ('GET', '/me/workout-suggestions'),
      ]) {
        for (final token in [null, 'desconhecido']) {
          final response = await call(
            method,
            path,
            token: token,
            body: _payload(),
          );
          expect(response.statusCode, 401, reason: '$method $path');
          final json = jsonDecode(await response.readAsString());
          expect(json['code'], 'unauthorized');
        }
      }
      expect(store.saved, isEmpty);
    },
  );

  test('PUT grava e GET devolve o onboarding do próprio perfil', () async {
    final put = await call(
      'PUT',
      '/me/onboarding',
      token: 'token-a',
      body: _payload(),
    );
    expect(put.statusCode, 200);
    final get = await call('GET', '/me/onboarding', token: 'token-a');
    final json = jsonDecode(await get.readAsString());
    expect(json['goal'], 'gain_muscle');
    expect(json['sports'][0], {
      'sport': 'running',
      'priority': 1,
      'weightPercent': 75,
    });
    expect(json['sports'][2]['weightPercent'], 10);
  });

  test('não expõe nem altera dados de outro usuário', () async {
    await call('PUT', '/me/onboarding', token: 'token-a', body: _payload());

    final other = await call('GET', '/me/onboarding', token: 'token-b');
    expect(other.statusCode, 404);
    expect(await other.readAsString(), isNot(contains('Dor ao agachar')));
    final suggestions = await call(
      'GET',
      '/me/workout-suggestions',
      token: 'token-b',
    );
    expect(suggestions.statusCode, 404);

    // Identidade enviada pelo cliente é ignorada: grava no perfil do token.
    final forged = {
      ..._payload(),
      'profileId': 'profile-a',
      'userId': 'profile-a',
    };
    forged['goal'] = 'lose_fat';
    final put = await call(
      'PUT',
      '/me/onboarding',
      token: 'token-b',
      body: forged,
    );
    expect(put.statusCode, 200);
    expect(store.saved['profile-a']!.goal, 'gain_muscle');
    expect(store.saved['profile-b']!.goal, 'lose_fat');
  });

  test(
    'valida a entrada com erro padronizado sem ecoar dados de saúde',
    () async {
      final bad = _payload()..['sports'] = ['running', 'running', 'cycling'];
      bad['consent'] = {'accepted': false, 'version': ''};
      bad['goal'] = 'invalido';
      final response = await call(
        'PUT',
        '/me/onboarding',
        token: 'token-a',
        body: bad,
      );
      expect(response.statusCode, 422);
      final json = jsonDecode(await response.readAsString());
      expect(json['code'], 'validation_failed');
      expect(json['fields'], containsPair('goal', isA<String>()));
      expect(json['fields'], contains('sports'));
      expect(json['fields'], contains('consent'));
      expect(store.saved, isEmpty);

      final notJson = await call(
        'PUT',
        '/me/onboarding',
        token: 'token-a',
        rawBody: '{x',
      );
      expect(notJson.statusCode, 400);
      expect(jsonDecode(await notJson.readAsString())['code'], 'invalid_json');
    },
  );

  test(
    'regras de saúde: descrição obrigatória e perfil 4 = treino adaptado',
    () {
      final noDescription = _payload();
      ((noDescription['health'] as Map)['personal'] as List)[1] = {
        'questionId': 'knee',
        'status': 'reported',
      };
      expect(
        parseOnboarding(noDescription).errors,
        contains('health.personal'),
      );

      expect(
        parseOnboarding(_payload(trainingProfile: 4)).errors,
        contains('health.trainingProfile'),
      );
      expect(
        parseOnboarding(_payload(trainingProfile: 4, gentle: true)).data,
        isNotNull,
      );
      expect(parseOnboarding(_payload(trainingProfile: 5)).data, isNull);
    },
  );

  group('performance (questionário esportivo)', () {
    Map<String, Object?> withPerf(Object? perf) => {
      ..._payload(),
      'performance': perf,
    };

    test('é opcional e ausente vira nulo', () {
      final parsed = parseOnboarding(_payload());
      expect(parsed.data!.performance, isNull);
      expect(parsed.data!.toJson()['performance'], isNull);
    });

    test('aceita ids e opções conhecidos', () {
      final parsed = parseOnboarding(
        withPerf({'experience': '2y5y', 'run_pace': 'na', 'frequency': '3'}),
      );
      expect(parsed.data!.performance, {
        'experience': '2y5y',
        'run_pace': 'na',
        'frequency': '3',
      });
    });

    test('rejeita pergunta, opção, tipo e tamanho inválidos', () {
      final invalid = <Object?>[
        {'desconhecida': 'na'},
        {'experience': 'lt50'},
        {'experience': 3},
        {'experience': 'x' * 100},
        ['experience'],
        {for (var i = 0; i < 21; i++) 'q$i': 'na'},
      ];
      for (final perf in invalid) {
        final parsed = parseOnboarding(withPerf(perf));
        expect(parsed.data, isNull, reason: '$perf');
        expect(parsed.errors.keys, contains('performance'));
      }
    });

    test(
      'PUT inválido responde 422 com fields e GET devolve performance',
      () async {
        final bad = await call(
          'PUT',
          '/me/onboarding',
          token: 'token-a',
          body: withPerf({'experience': 'nope'}),
        );
        expect(bad.statusCode, 422);
        final json = jsonDecode(await bad.readAsString());
        expect(json['code'], 'validation_failed');
        expect(json['fields']['performance'], isNotNull);

        await call(
          'PUT',
          '/me/onboarding',
          token: 'token-a',
          body: withPerf({'experience': 'gt5y'}),
        );
        final get = await call('GET', '/me/onboarding', token: 'token-a');
        expect(jsonDecode(await get.readAsString())['performance'], {
          'experience': 'gt5y',
        });
      },
    );
  });

  test('sugestões vêm do perfil de treino e da modalidade principal', () async {
    await call(
      'PUT',
      '/me/onboarding',
      token: 'token-a',
      body: _payload(trainingProfile: 4, gentle: true),
    );
    final response = await call(
      'GET',
      '/me/workout-suggestions',
      token: 'token-a',
    );
    expect(response.statusCode, 200);
    final json = jsonDecode(await response.readAsString());
    expect(json['primarySport'], 'running');
    expect(json['trainingProfile'], 4);
    expect(json['items'], isNotEmpty);
    expect(json['items'][0]['sport'], 'running');
    expect(json['items'][0]['intensity'], 'gentle');
  });
}
