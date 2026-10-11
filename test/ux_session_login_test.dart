import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/auth/presentation/access_screens.dart';
import 'package:limit_breaker/features/onboarding/presentation/entry_screens.dart';

GoRouter _router(Widget entry) => GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => entry),
    GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
    GoRoute(
      path: '/home',
      builder: (_, _) => const Scaffold(body: Text('HOME')),
    ),
    GoRoute(
      path: '/onboarding',
      builder: (_, _) => const Scaffold(body: Text('ONBOARDING')),
    ),
    GoRoute(
      path: '/register',
      builder: (_, _) => const Scaffold(body: Text('REGISTER')),
    ),
  ],
);

void main() {
  for (final (token, complete, destination) in [
    ('', false, '/login'),
    ('session', true, '/home'),
    ('session', false, '/onboarding'),
  ]) {
    testWidgets('splash resumes $destination by keyboard', (tester) async {
      FlutterSecureStorage.setMockInitialValues(
        token.isEmpty
            ? {}
            : {
                'local_api_session_token': token,
                'local_api_user_type': 'standard',
              },
      );
      final calls = <String>[];
      final router = _router(const SplashScreen());
      addTearDown(router.dispose);
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp.router(
                theme: AppTheme.dark,
                routerConfig: router,
              ),
            ),
          );
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  w.properties.button == true &&
                  w.properties.label == 'Entrar no Limit Breaker',
            ),
            findsOneWidget,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(tester.binding.focusManager.primaryFocus, isNotNull);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, destination);
          expect(
            calls,
            token.isEmpty
                ? isEmpty
                : containsAllInOrder(['/me', '/me/onboarding']),
          );
        },
        () => MockClient((request) async {
          calls.add(request.url.path);
          expect(request.headers['authorization'], 'Bearer session');
          if (request.url.path == '/me') {
            return http.Response('{"display_name":"QA"}', 200);
          }
          if (request.url.path == '/me/onboarding') {
            return complete
                ? http.Response('{"goal":"health"}', 200)
                : http.Response('{"code":"onboarding_not_found"}', 404);
          }
          throw StateError('Unexpected ${request.url.path}');
        }),
      );
    });
  }

  testWidgets('splash activates with Space', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final router = _router(const SplashScreen());
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
  });

  testWidgets('Login Tab reaches fields and Enter submits; error persists', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final router = _router(const LoginScreen());
    addTearDown(router.dispose);
    var calls = 0;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText).first)
              .focusNode
              .hasFocus,
          isTrue,
        );
        expect(
          tester.widget<TextField>(fields.first).autofillHints,
          contains(AutofillHints.username),
        );
        await tester.enterText(fields.first, 'qa@example.test');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText).at(1))
              .focusNode
              .hasFocus,
          isTrue,
        );
        await tester.enterText(fields.at(1), 'synthetic-password');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('Falha simulada'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        expect(find.text('Falha simulada'), findsOneWidget);
        for (final target in [
          find.widgetWithText(FilledButton, 'ENTRAR'),
          find.byTooltip('Mostrar senha'),
          fields.first,
          fields.at(1),
        ]) {
          final size = tester.getSize(target);
          expect(size.width, greaterThanOrEqualTo(44));
          expect(size.height, greaterThanOrEqualTo(44));
        }
      },
      () => MockClient((request) async {
        calls++;
        expect(request.url.path, '/auth/login');
        expect(jsonDecode(request.body), {
          'identifier': 'qa@example.test',
          'password': 'synthetic-password',
        });
        return http.Response(
          '{"code":"invalid_credentials","error":"Falha simulada"}',
          401,
        );
      }),
    );
  });
}
