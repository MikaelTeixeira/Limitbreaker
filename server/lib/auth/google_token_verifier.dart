import 'dart:async';
import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;

import 'register_fields.dart';

class InvalidGoogleToken implements Exception {}

class GoogleUnavailable implements Exception {}

class GoogleIdentity {
  const GoogleIdentity({
    required this.sub,
    required this.email,
    required this.name,
  });
  final String sub;
  final String email;
  final String? name;
}

class JwksDocument {
  const JwksDocument(this.body, this.cacheControl);
  final Map<String, dynamic> body;
  final String? cacheControl;
}

typedef JwksFetcher = Future<JwksDocument> Function();

/// Verifica ID tokens localmente com RS256 e chaves públicas rotativas do Google.
class GoogleIdTokenVerifier {
  GoogleIdTokenVerifier({
    required this.webClientId,
    required this.androidClientId,
    JwksFetcher? fetchJwks,
    DateTime Function()? now,
  }) : _fetchJwks = fetchJwks ?? _fetchFromGoogle,
       _now = now ?? DateTime.now;

  final String webClientId;
  final String androidClientId;
  final JwksFetcher _fetchJwks;
  final DateTime Function() _now;
  Map<String, Map<String, dynamic>> _keys = {};
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<GoogleIdentity> verify(
    String token, {
    bool requireRecent = false,
  }) async {
    if (token.isEmpty || token.length > 8192 || webClientId.isEmpty) {
      throw InvalidGoogleToken();
    }
    final parts = token.split('.');
    if (parts.length != 3) throw InvalidGoogleToken();
    Map<String, dynamic> header;
    try {
      header =
          (jsonDecode(
                    utf8.decode(
                      base64Url.decode(base64Url.normalize(parts[0])),
                    ),
                  )
                  as Map)
              .cast<String, dynamic>();
    } on FormatException {
      throw InvalidGoogleToken();
    } on TypeError {
      throw InvalidGoogleToken();
    }
    final kid = header['kid'];
    if (header['alg'] != 'RS256' || kid is! String || kid.isEmpty) {
      throw InvalidGoogleToken();
    }
    if (_now().isAfter(_expiresAt) || !_keys.containsKey(kid)) {
      await _refreshKeys();
    }
    final jwk = _keys[kid];
    if (jwk == null) throw InvalidGoogleToken();

    JWT verified;
    try {
      final key = JWTKey.fromJWK(jwk);
      if (key is! RSAPublicKey) throw InvalidGoogleToken();
      verified = JWT.verify(
        token,
        key,
        checkHeaderType: false,
        checkExpiresIn: false,
        checkNotBefore: false,
      );
    } on JWTException {
      throw InvalidGoogleToken();
    } on FormatException {
      throw InvalidGoogleToken();
    } on TypeError {
      throw InvalidGoogleToken();
    }
    final claims = verified.payload;
    if (claims is! Map) throw InvalidGoogleToken();
    final c = claims.cast<String, dynamic>();
    final allowed = {
      webClientId,
      if (androidClientId.isNotEmpty) androidClientId,
    };
    final aud = c['aud'];
    final audienceAllowed = aud is String
        ? allowed.contains(aud)
        : aud is List &&
              aud.any((item) => item is String && allowed.contains(item));
    final azp = c['azp'];
    final nowSeconds = _now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final exp = c['exp'];
    final iat = c['iat'];
    final nbf = c['nbf'];
    final authTime = c['auth_time'];
    final email = registrationEmail(c['email']);
    final sub = c['sub'];
    if ((c['iss'] != 'accounts.google.com' &&
            c['iss'] != 'https://accounts.google.com') ||
        !audienceAllowed ||
        (azp != null && (azp is! String || !allowed.contains(azp))) ||
        (aud is List && aud.length > 1 && azp == null) ||
        exp is! num ||
        exp <= nowSeconds - 60 ||
        iat is! num ||
        iat > nowSeconds + 60 ||
        nbf != null && (nbf is! num || nbf > nowSeconds + 60) ||
        c['email_verified'] != true ||
        email == null ||
        sub is! String ||
        sub.isEmpty ||
        sub.length > 255) {
      throw InvalidGoogleToken();
    }
    if (requireRecent &&
        (iat < nowSeconds - 600 ||
            authTime != null &&
                (authTime is! num ||
                    authTime < nowSeconds - 600 ||
                    authTime > nowSeconds + 60))) {
      throw InvalidGoogleToken();
    }
    final name = c['name'];
    return GoogleIdentity(
      sub: sub,
      email: email,
      name: name is String && name.trim().isNotEmpty ? name.trim() : null,
    );
  }

  Future<void> _refreshKeys() async {
    JwksDocument document;
    try {
      document = await _fetchJwks();
      final rawKeys = document.body['keys'];
      if (rawKeys is! List) throw FormatException('JWKS sem chaves');
      final keys = <String, Map<String, dynamic>>{};
      for (final raw in rawKeys) {
        if (raw is! Map) continue;
        final key = raw.cast<String, dynamic>();
        final kid = key['kid'];
        if (kid is String &&
            kid.isNotEmpty &&
            key['kty'] == 'RSA' &&
            (key['alg'] == null || key['alg'] == 'RS256') &&
            (key['use'] == null || key['use'] == 'sig') &&
            key['n'] is String &&
            key['e'] is String) {
          keys[kid] = key;
        }
      }
      _keys = keys;
      final match = RegExp(
        r'(?:^|,)\s*max-age=(\d+)',
        caseSensitive: false,
      ).firstMatch(document.cacheControl ?? '');
      final seconds = int.tryParse(match?.group(1) ?? '') ?? 0;
      _expiresAt = _now().add(Duration(seconds: seconds));
    } on GoogleUnavailable {
      rethrow;
    } on Exception {
      throw GoogleUnavailable();
    } on TypeError {
      throw GoogleUnavailable();
    }
  }
}

Future<JwksDocument> _fetchFromGoogle() async {
  final response = await http
      .get(Uri.https('www.googleapis.com', '/oauth2/v3/certs'))
      .timeout(const Duration(seconds: 5));
  if (response.statusCode != 200 || response.bodyBytes.length > 65536) {
    throw GoogleUnavailable();
  }
  final body = jsonDecode(response.body);
  if (body is! Map<String, dynamic>) throw GoogleUnavailable();
  return JwksDocument(body, response.headers['cache-control']);
}
