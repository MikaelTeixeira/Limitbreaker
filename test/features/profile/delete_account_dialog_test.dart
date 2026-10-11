import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/profile/presentation/delete_account_dialog.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) handler,
    Future<void> Function(GoRouter) body, {
    double scale = 1,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'qa',
      'local_api_user_type': 'standard',
    });
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  final deleted = await showDialog<bool>(
                    context: context,
                    builder: (_) => const DeleteAccountDialog(),
                  );
                  if (deleted == true && context.mounted) {
                    context.go('/welcome');
                  }
                },
                child: const Text('Abrir exclusão'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/welcome',
          builder: (_, _) => const Scaffold(body: Text('Boas-vindas')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.dark,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir exclusão'));
      await tester.pumpAndSettle();
      await body(router);
    }, () => MockClient(handler));
  }

  for (final (profile, googleMode) in [
    (<String, Object?>{'has_password': true}, false),
    (<String, Object?>{'has_password': false}, true),
    (<String, Object?>{}, false),
  ]) {
    testWidgets('GET /me $profile selects deletion mode', (tester) async {
      var profileReads = 0;
      await pump(
        tester,
        (request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/me');
          profileReads++;
          return http.Response(jsonEncode(profile), 200);
        },
        (_) async {
          expect(profileReads, 1);
          expect(
            find.text('Confirmar com Google'),
            googleMode ? findsOneWidget : findsNothing,
          );
          expect(
            find.widgetWithText(TextField, 'Sua senha'),
            googleMode ? findsNothing : findsOneWidget,
          );
          expect(find.text('EXCLUIR CONTA'), findsOneWidget);
        },
      );
    });
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).at(0), 'senha-sintetica');
    await tester.enterText(find.byType(TextField).at(1), ' EXCLUIR ');
    await tester.pumpAndSettle();
  }

  testWidgets(
    'disabled until password and confirmation; success clears session and navigates',
    (tester) async {
      var deletes = 0;
      await pump(
        tester,
        (request) async {
          expect(request.method, 'DELETE');
          expect(request.url.path, '/me');
          expect(jsonDecode(request.body), {'password': 'senha-sintetica'});
          deletes++;
          return http.Response('', 204);
        },
        (_) async {
          FilledButton button() => tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'EXCLUIR CONTA'),
          );
          expect(button().onPressed, isNull);
          await tester.enterText(
            find.byType(TextField).at(0),
            'senha-sintetica',
          );
          await tester.pump();
          expect(button().onPressed, isNull);
          await tester.enterText(find.byType(TextField).at(1), 'EXCLUIR');
          await tester.pump();
          expect(button().onPressed, isNotNull);
          await tester.tap(find.text('EXCLUIR CONTA'));
          await tester.pumpAndSettle();
          expect(deletes, 1);
          expect(find.text('Boas-vindas'), findsOneWidget);
          const storage = FlutterSecureStorage();
          expect(await storage.read(key: 'local_api_session_token'), isNull);
          expect(await storage.read(key: 'local_api_user_type'), isNull);
        },
      );
    },
  );

  for (final (code, expected) in [
    ('invalid_password', 'Senha incorreta. Confira e tente novamente.'),
    (
      'last_admin',
      'Esta é a única conta de administrador. Promova outra conta antes de excluir.',
    ),
  ]) {
    testWidgets('$code displays safe message and keeps session', (
      tester,
    ) async {
      await pump(
        tester,
        (_) async =>
            http.Response(jsonEncode({'code': code, 'error': 'DADO CRU'}), 403),
        (_) async {
          await fill(tester);
          await tester.tap(find.text('EXCLUIR CONTA'));
          await tester.pumpAndSettle();
          expect(find.text(expected), findsOneWidget);
          expect(find.textContaining('DADO CRU'), findsNothing);
          expect(
            await const FlutterSecureStorage().read(
              key: 'local_api_session_token',
            ),
            'qa',
          );
        },
      );
    });
  }

  testWidgets('200% text scale has no overflow', (tester) async {
    await pump(tester, (_) async => http.Response('', 204), (_) async {
      expect(find.byType(DeleteAccountDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, scale: 2);
  });
}
