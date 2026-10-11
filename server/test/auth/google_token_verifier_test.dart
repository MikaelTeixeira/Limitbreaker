import 'dart:io';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:limit_breaker_local_api/auth/google_token_verifier.dart';
import 'package:test/test.dart';

const webId = 'web-client';
const androidId = 'android-client';

void main() {
  final privateKey = RSAPrivateKey(
    File('test/fixtures/google_test_private.pem').readAsStringSync(),
  );
  final jwk = privateKey.toJWK(keyID: 'test-kid')
    ..remove('d')
    ..remove('p')
    ..remove('q')
    ..remove('dp')
    ..remove('dq')
    ..remove('qi');
  var fetches = 0;
  final verifier = GoogleIdTokenVerifier(
    webClientId: webId,
    androidClientId: androidId,
    fetchJwks: () async {
      fetches++;
      return JwksDocument({
        'keys': [jwk],
      }, 'public, max-age=3600');
    },
  );

  String token({
    String? audience,
    String? issuer,
    bool verified = true,
    int? expiry,
    String kid = 'test-kid',
    RSAPrivateKey? key,
    int? authTime,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return JWT(
      {
        'email': 'google@example.test',
        'email_verified': verified,
        'name': 'Google Test',
        'exp': expiry ?? now + 3600,
        if (authTime != null) 'auth_time': authTime,
      },
      header: {'kid': kid},
      issuer: issuer ?? 'https://accounts.google.com',
      audience: Audience.one(audience ?? webId),
      subject: 'google-sub',
    ).sign(key ?? privateKey, algorithm: JWTAlgorithm.RS256);
  }

  test('verifica RS256, claims e cache JWKS', () async {
    final first = await verifier.verify(token());
    expect(first.sub, 'google-sub');
    expect(first.email, 'google@example.test');
    await verifier.verify(token(audience: androidId));
    expect(fetches, 1);
  });

  test(
    'rejeita audience, issuer, expiração, e-mail, assinatura e kid',
    () async {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      for (final bad in [
        token(audience: 'wrong'),
        token(issuer: 'wrong'),
        token(expiry: now - 120),
        token(verified: false),
        token(kid: 'unknown'),
        '${token().substring(0, token().length - 2)}xx',
      ]) {
        expect(() => verifier.verify(bad), throwsA(isA<InvalidGoogleToken>()));
      }
    },
  );

  test('confirmação recente rejeita autenticação antiga', () async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    expect(
      () => verifier.verify(token(authTime: now - 700), requireRecent: true),
      throwsA(isA<InvalidGoogleToken>()),
    );
    await verifier.verify(token(authTime: now - 20), requireRecent: true);
  });
}
