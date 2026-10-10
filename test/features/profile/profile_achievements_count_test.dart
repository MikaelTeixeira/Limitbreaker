import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/core/widgets/brand_widgets.dart';
import 'package:limit_breaker/features/profile/presentation/profile_screen.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

Map<String, dynamic> _workout(String day) => {
  'category': 'strength',
  'performed_at': '${day}T12:00:00',
  'exercises': <Object>[],
};

Future<void> _pumpProfile(
  WidgetTester tester,
  http.Response Function() workouts,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-teste',
  });
  await tester.binding.setSurfaceSize(const Size(390, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final client = MockClient((request) async {
    if (request.url.path == '/workouts') return workouts();
    if (request.url.path == '/me/onboarding') {
      return http.Response('{"code":"onboarding_not_found"}', 404);
    }
    throw StateError('Rota HTTP inesperada: ${request.url.path}');
  });
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          muscleAttributesProvider.overrideWith((_) async => []),
          categoryAttributesProvider.overrideWith((_) async => []),
          achievementsProvider.overrideWith((_) async => []),
          profileStatsProvider.overrideWith(
            (_) async => throw StateError('sem estatísticas'),
          ),
          myProfileProvider.overrideWith((_) async => <String, dynamic>{}),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }, () => client);
}

/// Valor exibido no MetricTile cujo rótulo é "conquistas".
String _count(WidgetTester tester) => tester
    .widgetList<MetricTile>(find.byType(MetricTile))
    .firstWhere((t) => t.label == 'conquistas')
    .value;

void main() {
  testWidgets('contador mostra as conquistas oficiais desbloqueadas', (
    tester,
  ) async {
    // 3 dias seguidos: Primeiro treino + Sequência de 3 dias = 2.
    await _pumpProfile(
      tester,
      () => http.Response(
        jsonEncode({
          'items': [
            _workout('2026-01-01'),
            _workout('2026-01-02'),
            _workout('2026-01-03'),
          ],
        }),
        200,
      ),
    );
    expect(_count(tester), '2');
  });

  testWidgets('sem treinos o contador é 0', (tester) async {
    await _pumpProfile(tester, () => http.Response('{"items":[]}', 200));
    expect(_count(tester), '0');
  });

  testWidgets('erro na API mantém o contador em 0 sem exceção', (tester) async {
    await _pumpProfile(tester, () => http.Response('{"error":"x"}', 500));
    expect(_count(tester), '0');
    expect(tester.takeException(), isNull);
  });
}
