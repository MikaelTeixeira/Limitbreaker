import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import '../auth/google_account_store.dart';
import '../auth/google_token_verifier.dart';
import '../friends/friend_code.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

typedef CreateSession =
    Future<String> Function({required String userId, String? profileId});

class GoogleAuthRoutes {
  GoogleAuthRoutes({
    required this.verifier,
    required this.accounts,
    required this.createSession,
    AttemptLimiter? limiter,
    String Function(Request)? clientIp,
  }) : _limiter =
           limiter ??
           AttemptLimiter(max: 20, window: const Duration(minutes: 1)),
       _clientIp = clientIp ?? _connectionIp;

  final GoogleIdTokenVerifier verifier;
  final GoogleAccountStore accounts;
  final CreateSession createSession;
  final AttemptLimiter _limiter;
  final String Function(Request) _clientIp;

  Future<Response> login(Request request) async {
    if (!_limiter.tryAcquire(_clientIp(request))) {
      return apiError(
        429,
        'rate_limited',
        'Muitas tentativas. Tente novamente.',
      );
    }
    final raw = await request.readAsString();
    if (raw.length > 12288) return _validation();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return _validation();
    }
    final idToken = decoded is Map ? decoded['idToken'] : null;
    if (idToken is! String || idToken.isEmpty || idToken.length > 8192) {
      return _validation();
    }
    GoogleIdentity identity;
    try {
      identity = await verifier.verify(idToken);
    } on InvalidGoogleToken {
      return apiError(401, 'invalid_google_token', 'Token Google inválido.');
    } on GoogleUnavailable {
      return apiError(503, 'google_unavailable', 'Google indisponível.');
    }
    GoogleAccount account;
    try {
      account = await accounts.resolve(identity);
    } on GoogleAccountConflict {
      return apiError(401, 'invalid_google_token', 'Token Google inválido.');
    }
    if (!account.isActive) {
      return apiError(403, 'account_disabled', 'Conta desativada.');
    }
    final token = await createSession(
      userId: account.userId,
      profileId: account.profileId,
    );
    return Response.ok(
      jsonEncode({
        'id': account.userId,
        'email': account.email,
        'display_name': account.displayName,
        'user_type': account.userType,
        'token': token,
        'isNewAccount': account.isNewAccount,
        'onboardingComplete': account.onboardingComplete,
      }),
      headers: apiHeaders,
    );
  }

  Response _validation() => apiError(
    422,
    'validation_failed',
    'Confira os campos informados.',
    fields: {'idToken': 'Informe o token Google.'},
  );
}

String _connectionIp(Request request) {
  final connection = request.context['shelf.io.connection_info'];
  if (connection is HttpConnectionInfo) return connection.remoteAddress.address;
  return 'unknown';
}
