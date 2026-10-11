import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/app.dart';
import 'package:limit_breaker/app/router/app_router.dart';
import 'package:limit_breaker/features/auth/presentation/access_screens.dart';
import 'package:limit_breaker/features/onboarding/application/onboarding_service.dart';
import 'package:limit_breaker/features/onboarding/application/onboarding_submission.dart';
import 'package:limit_breaker/features/onboarding/domain/questionnaires.dart';
import 'package:limit_breaker/features/onboarding/presentation/onboarding_screen.dart';
import 'package:limit_breaker/features/legal/presentation/terms_screen.dart';
import 'package:limit_breaker/features/workouts/presentation/suggested_workout_screen.dart';
import 'package:limit_breaker/shared/data/local_api.dart';
import 'package:limit_breaker/shared/models/models.dart';

class _FakeOnboardingService extends OnboardingService {
  _FakeOnboardingService({
    this.failures = 0,
    this.errorMessage = 'Falha no envio.',
  }) : super(LocalApi.instance);

  int failures;
  final String errorMessage;
  final submissions = <OnboardingSubmission>[];

  @override
  Future<Map<String, dynamic>> currentProfile() async => {
    'age': 29,
    'height_cm': 171.5,
    'weight_kg': 70.2,
  };

  @override
  Future<void> save(OnboardingSubmission submission) async {
    submissions.add(submission);
    if (failures > 0) {
      failures--;
      throw LocalApiException(errorMessage);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> suggestions() async => [
    {
      'title': 'Rotina da API',
      'focus': 'Foco sintetico',
      'durationMinutes': 23,
      'steps': ['Etapa alfa', 'Etapa beta'],
    },
  ];
}

GoRouter _onboardingRouter() => GoRouter(
  initialLocation: '/onboarding',
  routes: [
    GoRoute(
      path: '/onboarding',
      builder: (_, _) => const OnboardingScreen(existingAccount: true),
    ),
    GoRoute(
      path: '/home',
      builder: (_, _) => const Scaffold(body: Text('HOME')),
    ),
    GoRoute(
      path: '/login',
      builder: (_, _) => const Scaffold(body: Text('LOGIN')),
    ),
  ],
);

Future<void> _advance(WidgetTester tester) async {
  await tester.tap(find.text('CONTINUAR').last);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _completeOnboarding(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Idade'), '29');
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Altura (cm)'),
    '171,5',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Peso (kg)'),
    '70,2',
  );
  await _advance(tester);

  await tester.tap(find.text('Melhorar condicionamento'));
  await _advance(tester);

  await _tapVisible(tester, 'PRIMÁRIO · 75%');
  await tester.drag(find.byType(PageView).last, const Offset(-600, 0));
  await tester.pumpAndSettle();
  await _tapVisible(tester, 'SECUNDÁRIO · 15%');
  await tester.drag(find.byType(PageView).last, const Offset(-600, 0));
  await tester.pumpAndSettle();
  await _tapVisible(tester, 'TERCIÁRIO · 10%');
  await _advance(tester);

  // Saúde geral: 8 perguntas sim/não respondidas com "Não" + rotina Ativa.
  for (final q in readinessQuestions) {
    final row = find.ancestor(
      of: find.text(q.text),
      matching: find.byType(Column),
    );
    final no = find.descendant(of: row.first, matching: find.text('Não'));
    await tester.ensureVisible(no.first);
    await tester.pumpAndSettle();
    await tester.tap(no.first);
    await tester.pumpAndSettle();
  }
  await _tapVisible(tester, 'Ativa');
  await _advance(tester);

  // Questionário esportivo: escolhe a segunda opção de cada pergunta.
  for (final q in performanceQuestions) {
    await _tapVisible(tester, q.options[1].label);
  }
  await _advance(tester);

  await tester.tap(find.text('Nenhuma condição relevante informada'));
  await _advance(tester);

  await tester.tap(find.text('Não possuo'));
  await _advance(tester);

  await tester.tap(find.byType(CheckboxListTile));
  await tester.pumpAndSettle();
  await tester.tap(find.text('CONCLUIR'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('onboarding salvo navega para home', (tester) async {
    final service = _FakeOnboardingService();
    final router = _onboardingRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appRouterProvider.overrideWithValue(router),
          onboardingServiceProvider.overrideWithValue(service),
        ],
        child: const LimitBreakerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await _completeOnboarding(tester);

    expect(router.routeInformationProvider.value.uri.path, '/home');
    expect(service.submissions, hasLength(1));
    expect(service.submissions.single.toJson()['consent'], {
      'accepted': true,
      'version': termsVersion,
    });
    expect(termsVersion, '0.3');
    expect(service.submissions.single.sports, hasLength(3));
    expect(service.submissions.single.performance, {
      for (final q in performanceQuestions) q.id: q.options[1].id,
    });
    expect(
      service.submissions.single.personal.where(
        (d) => d.status == DisclosureStatus.reported,
      ),
      isEmpty,
    );
  });

  testWidgets(
    'falha preserva etapa e permite novo envio sem marcar conclusão',
    (tester) async {
      final service = _FakeOnboardingService(failures: 1);
      final router = _onboardingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            onboardingServiceProvider.overrideWithValue(service),
          ],
          child: const LimitBreakerApp(),
        ),
      );
      await tester.pumpAndSettle();

      await _completeOnboarding(tester);
      expect(
        find.text('Não foi possível salvar. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.text('CONCLUIR'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/onboarding');
      expect(service.submissions, hasLength(1));

      await tester.tap(find.text('CONCLUIR'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/home');
      expect(service.submissions, hasLength(2));
    },
  );

  testWidgets('erro remoto não exibe marcador reservado ao usuário', (
    tester,
  ) async {
    const marker = 'MARCADOR_RESTRITO_TESTE';
    final service = _FakeOnboardingService(
      failures: 1,
      errorMessage: 'Falha: $marker',
    );
    final router = _onboardingRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appRouterProvider.overrideWithValue(router),
          onboardingServiceProvider.overrideWithValue(service),
        ],
        child: const LimitBreakerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await _completeOnboarding(tester);
    expect(find.textContaining(marker), findsNothing);
    expect(
      find.text('Não foi possível salvar. Tente novamente.'),
      findsOneWidget,
    );
    expect(router.routeInformationProvider.value.uri.path, '/onboarding');
  });

  for (final status in [200, 404]) {
    testWidgets('login decide rota após GET onboarding $status', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path == '/auth/login') {
          return http.Response(
            '{"token":"token-teste","user_type":"standard"}',
            200,
          );
        }
        if (request.url.path == '/me/onboarding') {
          return status == 200
              ? http.Response('{"goal":"health"}', 200)
              : http.Response('{"code":"onboarding_not_found"}', 404);
        }
        if (request.url.path == '/me') {
          return http.Response(
            '{"age":29,"height_cm":171.5,"weight_kg":70.2}',
            200,
          );
        }
        throw StateError('Rota HTTP inesperada: ${request.url.path}');
      });
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('HOME')),
          ),
          GoRoute(
            path: '/onboarding',
            builder: (_, _) => const OnboardingScreen(existingAccount: true),
          ),
        ],
      );
      addTearDown(router.dispose);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appRouterProvider.overrideWithValue(router)],
            child: const LimitBreakerApp(),
          ),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Nome de usuário ou e-mail'),
          'conta_teste',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Senha'),
          'senha_teste',
        );
        await tester.tap(find.text('ENTRAR'));
        await tester.pumpAndSettle();
      }, () => client);

      expect(
        requests,
        containsAllInOrder(['POST /auth/login', 'GET /me/onboarding']),
      );
      expect(
        router.routeInformationProvider.value.uri.path,
        status == 200 ? '/home' : '/onboarding',
      );
    });
  }

  testWidgets('sugestões mostram valores recebidos da API simulada', (
    tester,
  ) async {
    final service = _FakeOnboardingService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onboardingServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(home: SuggestedWorkoutScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ROTINA DA API'), findsOneWidget);
    expect(find.text('Foco sintetico · 23 min'), findsOneWidget);
    expect(find.text('• Etapa alfa'), findsOneWidget);
    expect(find.text('• Etapa beta'), findsOneWidget);
  });
}
