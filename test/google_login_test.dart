import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/auth/application/google_login_flow.dart';
import 'package:limit_breaker/features/auth/application/google_sign_in_service.dart';
import 'package:limit_breaker/features/auth/domain/google_login.dart';
import 'package:limit_breaker/features/auth/presentation/google_sign_in_button.dart';

class _CancelledSignIn extends GoogleSignInService {
  @override
  bool get usesRenderedButton => false;
  @override
  Future<String?> authenticate() async => null;
}

void main() {
  test('outcome, destination, route and missing completion', () {
    for (final (admin, fresh, complete, destination, route) in [
      (true, false, true, GoogleLoginDestination.admin, '/admin'),
      (false, true, true, GoogleLoginDestination.onboarding, '/onboarding'),
      (false, false, false, GoogleLoginDestination.onboarding, '/onboarding'),
      (false, false, true, GoogleLoginDestination.home, '/home'),
    ]) {
      expect(
        googleLoginDestination(
          isAdministrator: admin,
          isNewAccount: fresh,
          onboardingComplete: complete,
        ),
        destination,
      );
      expect(googleLoginRoute(destination), route);
    }
    expect(
      GoogleLoginOutcome.fromJson(const {}).destination,
      GoogleLoginDestination.onboarding,
    );
    expect(
      GoogleLoginOutcome.fromJson(const {
        'user_type': 'administrator',
        'isNewAccount': true,
      }).destination,
      GoogleLoginDestination.admin,
    );
  });

  test('API error codes have safe messages', () {
    for (final code in [
      'invalid_google_token',
      'account_disabled',
      'rate_limited',
      'google_unavailable',
    ]) {
      expect(googleLoginErrorMessage(code), isNotEmpty);
      expect(googleLoginErrorMessage(code), isNot(contains('DADO CRU')));
    }
    expect(googleLoginErrorMessage('account_disabled'), contains('desativada'));
    expect(
      googleLoginErrorMessage('rate_limited'),
      contains('Muitas tentativas'),
    );
  });

  for (final (status, code, fresh, complete, route) in [
    (200, '', true, false, '/onboarding'),
    (200, '', false, true, '/home'),
    (401, 'invalid_google_token', false, false, ''),
    (403, 'account_disabled', false, false, ''),
    (429, 'rate_limited', false, false, ''),
    (503, 'google_unavailable', false, false, ''),
  ]) {
    test('POST /auth/google $status $code', () async {
      FlutterSecureStorage.setMockInitialValues({});
      var calls = 0;
      await http.runWithClient(
        () async {
          final result = await loginWithGoogleToken('synthetic-token');
          expect(calls, 1);
          if (status == 200) {
            expect(result.route, route);
            expect(result.error, isNull);
            expect(
              await const FlutterSecureStorage().read(
                key: 'local_api_session_token',
              ),
              'synthetic-session',
            );
            expect(
              await const FlutterSecureStorage().read(
                key: 'local_api_auth_method',
              ),
              'google',
            );
          } else {
            expect(result.route, isNull);
            expect(result.error, googleLoginErrorMessage(code));
            expect(result.error, isNot(contains('DADO CRU')));
            expect(
              await const FlutterSecureStorage().read(
                key: 'local_api_session_token',
              ),
              isNull,
            );
          }
        },
        () => MockClient((request) async {
          calls++;
          expect(request.method, 'POST');
          expect(request.url.path, '/auth/google');
          expect(jsonDecode(request.body), {'idToken': 'synthetic-token'});
          return status == 200
              ? http.Response(
                  jsonEncode({
                    'token': 'synthetic-session',
                    'user_type': 'standard',
                    'isNewAccount': fresh,
                    'onboardingComplete': complete,
                  }),
                  200,
                )
              : http.Response(
                  jsonEncode({'code': code, 'error': 'DADO CRU'}),
                  status,
                );
        }),
      );
    });
  }

  testWidgets('canceling Google picker is not an error', (tester) async {
    var received = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          googleSignInServiceProvider.overrideWithValue(_CancelledSignIn()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: GoogleSignInButton(
              onIdToken: (_) async {
                received++;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(OutlinedButton));
    await tester.pumpAndSettle();
    expect(received, 0);
    expect(find.text(googleSignInFailedMessage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
