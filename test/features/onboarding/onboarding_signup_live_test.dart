import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:limit_breaker/app/app.dart';
import 'package:limit_breaker/app/router/app_router.dart';
import 'package:limit_breaker/features/onboarding/presentation/onboarding_screen.dart';

/// Cadastro ponta a ponta contra a API REAL em 127.0.0.1:8080 (grava no banco).
/// Só roda com `LIMITBREAKER_LIVE_API=1`.
final _live = Platform.environment['LIMITBREAKER_LIVE_API'] == '1';
const _tokenKey = 'local_api_session_token';
const _password = 'Qa!Teste#2026x';

GoRouter _router() => GoRouter(
  initialLocation: '/onboarding',
  routes: [
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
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

Future<void> _fillStep1(WidgetTester tester, String id) async {
  Future<void> enter(String label, String value) =>
      tester.enterText(find.widgetWithText(TextFormField, label), value);
  await enter('Nome de exibição', 'QA Teste');
  await enter('E-mail', '$id@example.com');
  await enter('Nome de usuário', id);
  await enter('Senha', _password);
  await enter('Idade', '30');
  await enter('Altura (cm)', '175');
  await enter('Peso (kg)', '75');
}

Future<void> _stepsTwoToSeven(WidgetTester tester) async {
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

  await tester.tap(find.text('Nenhuma condição relevante informada'));
  await tester.tap(find.text('Ativa'));
  await _advance(tester);

  await tester.tap(find.text('Nenhuma condição relevante informada'));
  await _advance(tester);

  await tester.tap(find.text('Não possuo'));
  await _advance(tester);

  await tester.tap(find.byType(CheckboxListTile));
  await tester.pumpAndSettle();
}

/// Toca em CONCLUIR e espera a rede real responder.
Future<void> _conclude(WidgetTester tester, bool Function() done) async {
  await tester.tap(find.text('CONCLUIR'));
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

Future<void> _mount(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appRouterProvider.overrideWithValue(router)],
      child: const LimitBreakerApp(),
    ),
  );
  await tester.pumpAndSettle();
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final id = 'qa_$stamp';

  setUpAll(() => HttpOverrides.global = null);

  testWidgets('A: cadastro novo termina em /home com token salvo', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = _router();
    addTearDown(router.dispose);
    await _mount(tester, router);

    await _fillStep1(tester, id);
    await _advance(tester);
    await _stepsTwoToSeven(tester);
    await _conclude(tester, () => _path(router) == '/home');

    // ignore: avoid_print
    print('Usuário criado: $id / $id@example.com');
    expect(_path(router), '/home');
    final token = await const FlutterSecureStorage().read(key: _tokenKey);
    expect(token, isNotNull);
    expect(token, isNotEmpty);

    await tester.runAsync(() async {
      final client = HttpClient();
      Future<(int, String)> call(
        String method,
        String path,
        Object? body,
      ) async {
        final req = await client.openUrl(
          method,
          Uri.parse('http://127.0.0.1:8080$path'),
        );
        req.headers.contentType = ContentType.json;
        if (body == null) req.headers.set('authorization', 'Bearer $token');
        if (body != null) req.write(body);
        final res = await req.close();
        final text = await res.transform(const SystemEncoding().decoder).join();
        return (res.statusCode, text);
      }

      final login = await call(
        'POST',
        '/auth/login',
        '{"identifier":"$id","password":"$_password"}',
      );
      expect(login.$1, 200, reason: login.$2);
      final onboarding = await call('GET', '/me/onboarding', null);
      expect(onboarding.$1, 200, reason: onboarding.$2);
      client.close();
    });
  }, skip: !_live);

  testWidgets(
    'B: repetir usuário/e-mail volta à etapa 1 com campos preservados',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = _router();
      addTearDown(router.dispose);
      await _mount(tester, router);

      await _fillStep1(tester, id);
      await _advance(tester);
      await _stepsTwoToSeven(tester);
      final duplicate = find.textContaining(
        RegExp('já está cadastrado|já está em uso'),
      );
      await _conclude(tester, () => duplicate.evaluate().isNotEmpty);

      expect(duplicate, findsOneWidget);
      expect(_path(router), '/onboarding');
      expect(find.text('ETAPA 1 / 7'), findsOneWidget);
      String value(String label) => tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, label))
          .controller!
          .text;
      expect(value('E-mail'), '$id@example.com');
      expect(value('Nome de usuário'), id);
      expect(value('Idade'), '30');
    },
    skip: !_live,
  );
}
