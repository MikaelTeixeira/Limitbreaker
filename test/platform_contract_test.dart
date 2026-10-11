import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:limit_breaker/features/legal/presentation/terms_screen.dart';

void main() {
  testWidgets('/terms loads the bundled version 0.3 document', (tester) async {
    final router = GoRouter(
      routes: [GoRoute(path: '/terms', builder: (_, _) => const TermsScreen())],
      initialLocation: '/terms',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/terms');
    expect(find.textContaining('Versão 0.3'), findsWidgets);
    expect(find.text('Não foi possível carregar os termos.'), findsNothing);
  });

  test('Android manifest declares INTERNET permission', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(
      manifest,
      matches(
        RegExp(
          r'<uses-permission\s+android:name="android\.permission\.INTERNET"\s*/>',
        ),
      ),
    );
  });
}
