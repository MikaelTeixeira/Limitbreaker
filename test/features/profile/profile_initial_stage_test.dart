import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/onboarding/domain/questionnaires.dart';
import 'package:limit_breaker/features/profile/presentation/profile_screen.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

Future<void> _pumpProfile(
  WidgetTester tester,
  http.Response Function() onboarding,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-teste',
  });
  final client = MockClient((request) async {
    if (request.url.path == '/me/onboarding') return onboarding();
    throw StateError('Rota HTTP inesperada: ${request.url.path}');
  });
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ProviderScope(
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

void main() {
  testWidgets('performance presente mostra o nível calculado', (tester) async {
    const answers = {
      'experience': '2y5y',
      'frequency': '4',
      'bench_ratio': '75_100',
      'squat_ratio': '125_175',
      'run_pace': '5_6',
    };
    final expected = const QuestionnaireScoring().initialStage(answers)!;

    await _pumpProfile(
      tester,
      () => http.Response(
        '{"goal":"health","performance":{"experience":"2y5y","frequency":"4",'
        '"bench_ratio":"75_100","squat_ratio":"125_175","run_pace":"5_6"}}',
        200,
      ),
    );

    expect(find.text('Nível inicial: ${expected.label}'), findsOneWidget);
    expect(find.text('Nível pendente'), findsNothing);
  });

  testWidgets('performance ausente mostra Nível pendente', (tester) async {
    await _pumpProfile(tester, () => http.Response('{"goal":"health"}', 200));

    expect(find.text('Nível pendente'), findsOneWidget);
    expect(find.textContaining('Nível inicial'), findsNothing);
  });

  testWidgets('onboarding inexistente (404) mostra Nível pendente', (
    tester,
  ) async {
    await _pumpProfile(
      tester,
      () => http.Response('{"code":"onboarding_not_found"}', 404),
    );

    expect(find.text('Nível pendente'), findsOneWidget);
  });
}
