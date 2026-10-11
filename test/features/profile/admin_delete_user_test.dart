import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/admin/presentation/admin_screen.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) handler,
    Future<void> Function() body,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'qa',
      'local_api_user_type': 'administrator',
    });
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const AdminScreen()),
        GoRoute(path: '/login', builder: (_, _) => const Text('Login')),
      ],
    );
    addTearDown(router.dispose);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contas'));
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(handler));
  }

  for (final (status, code, expected) in [
    (204, '', 'Conta excluída.'),
    (
      409,
      'cannot_delete_admin',
      'Contas de administrador não podem ser excluídas por aqui.',
    ),
  ]) {
    testWidgets('admin delete $status confirms and reports outcome', (
      tester,
    ) async {
      var deletes = 0;
      await pump(
        tester,
        (request) async {
          if (request.method == 'DELETE' &&
              request.url.path == '/admin/users/u1') {
            deletes++;
            return status == 204
                ? http.Response('', 204)
                : http.Response(
                    jsonEncode({'code': code, 'error': 'DADO CRU'}),
                    status,
                  );
          }
          if (request.url.path == '/admin/users') {
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'u1',
                    'display_name': 'Ana',
                    'username': 'ana',
                    'user_type': 'standard',
                    'is_active': true,
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{"items":[]}', 200);
        },
        () async {
          expect(find.text('Ana'), findsOneWidget);
          await tester.tap(find.byType(PopupMenuButton<String>).last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Excluir conta').last);
          await tester.pumpAndSettle();
          expect(find.text('Excluir conta?'), findsOneWidget);
          expect(deletes, 0);
          await tester.tap(find.text('EXCLUIR'));
          await tester.pumpAndSettle();
          expect(deletes, 1);
          expect(find.text(expected), findsOneWidget);
          expect(find.textContaining('DADO CRU'), findsNothing);
        },
      );
    });
  }
}
