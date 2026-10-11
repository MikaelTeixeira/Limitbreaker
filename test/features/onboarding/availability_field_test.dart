import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/onboarding/application/onboarding_service.dart';
import 'package:limit_breaker/features/onboarding/domain/field_availability.dart';
import 'package:limit_breaker/features/onboarding/presentation/availability_field.dart';
import 'package:limit_breaker/features/onboarding/presentation/onboarding_screen.dart';
import 'package:limit_breaker/shared/data/local_api.dart';

class _ExistingAccountService extends OnboardingService {
  _ExistingAccountService() : super(LocalApi.instance);

  @override
  Future<Map<String, dynamic>> currentProfile() async => {
    'age': 30,
    'height_cm': 170,
    'weight_kg': 70,
  };
}

void main() {
  testWidgets('email: debounce, checking, available, taken and neutral 429', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final freeResponse = Completer<http.Response>();
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final statuses = <AvailabilityStatus>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AvailabilityTextField(
                field: AvailabilityField.email,
                controller: controller,
                label: 'E-mail',
                onStatusChanged: statuses.add,
              ),
            ),
          ),
        );
        final field = find.byType(TextFormField);
        await tester.enterText(field, 'bad');
        await tester.pump(const Duration(milliseconds: 500));
        expect(requests, isEmpty);
        await tester.enterText(field, 'free@example.test');
        await tester.pump(const Duration(milliseconds: 499));
        expect(requests, isEmpty);
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.text('Verificando...'), findsOneWidget);
        freeResponse.complete(
          http.Response('{"email":{"available":true}}', 200),
        );
        await tester.pump();
        expect(find.text('E-mail disponível.'), findsOneWidget);

        await tester.enterText(field, 'taken@example.test');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(find.textContaining('já está cadastrado'), findsOneWidget);

        await tester.enterText(field, 'limited@example.test');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(find.text('Verificando...'), findsNothing);
        expect(find.textContaining('já está cadastrado'), findsNothing);
        expect(statuses.last, AvailabilityStatus.unknown);
      },
      () => MockClient((request) async {
        requests.add(request);
        expect(request.method, 'GET');
        expect(request.url.path, '/auth/availability');
        expect(request.url.queryParameters.keys, {'email'});
        if (request.url.queryParameters['email'] == 'limited@example.test') {
          return http.Response('{"code":"rate_limited"}', 429);
        }
        if (request.url.queryParameters['email'] == 'free@example.test') {
          return freeResponse.future;
        }
        final available =
            request.url.queryParameters['email'] != 'taken@example.test';
        return http.Response('{"email":{"available":$available}}', 200);
      }),
    );
    expect(requests, hasLength(3));
  });

  testWidgets('username discards stale availability after text changes', (
    tester,
  ) async {
    final oldResponse = Completer<http.Response>();
    final calls = <String>[];
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AvailabilityTextField(
                field: AvailabilityField.username,
                controller: controller,
                label: 'Nome de usuário',
                onStatusChanged: (_) {},
              ),
            ),
          ),
        );
        final field = find.byType(TextFormField);
        await tester.enterText(field, 'old_name');
        await tester.pump(const Duration(milliseconds: 500));
        expect(calls, ['old_name']);
        await tester.enterText(field, 'new_name');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(find.text('Nome de usuário disponível.'), findsOneWidget);
        oldResponse.complete(
          http.Response('{"username":{"available":false}}', 200),
        );
        await tester.pump();
        expect(find.text('Nome de usuário disponível.'), findsOneWidget);
        expect(find.textContaining('já está em uso'), findsNothing);
      },
      () => MockClient((request) {
        expect(request.url.queryParameters.keys, {'username'});
        final username = request.url.queryParameters['username']!;
        calls.add(username);
        return username == 'old_name'
            ? oldResponse.future
            : Future.value(
                http.Response('{"username":{"available":true}}', 200),
              );
      }),
    );
    expect(calls, ['old_name', 'new_name']);
  });

  testWidgets(
    'taken identifier blocks continuing; existing account makes no lookup',
    (tester) async {
      final requests = <http.Request>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nome de exibição'),
            'QA Teste',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'E-mail'),
            'taken@example.test',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nome de usuário'),
            'free_user',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Senha'),
            'synthetic123',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Idade'),
            '30',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Altura (cm)'),
            '170',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Peso (kg)'),
            '70',
          );
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump();
          expect(find.textContaining('já está cadastrado'), findsOneWidget);
          await tester.tap(find.text('CONTINUAR').last);
          await tester.pumpAndSettle();
          expect(find.text('ETAPA 1 / 8'), findsOneWidget);
          expect(
            find.text('Corrija os dados já cadastrados para continuar.'),
            findsOneWidget,
          );

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                onboardingServiceProvider.overrideWithValue(
                  _ExistingAccountService(),
                ),
              ],
              child: const MaterialApp(
                home: OnboardingScreen(existingAccount: true),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(AvailabilityTextField), findsNothing);
          expect(
            requests.where((r) => r.url.path == '/auth/availability'),
            hasLength(2),
          );
        },
        () => MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/auth/availability') {
            return http.Response(
              request.url.queryParameters.containsKey('email')
                  ? '{"email":{"available":false}}'
                  : '{"username":{"available":true}}',
              200,
            );
          }
          throw StateError(
            'Unexpected request: ${request.method} ${request.url.path}',
          );
        }),
      );
    },
  );
}
