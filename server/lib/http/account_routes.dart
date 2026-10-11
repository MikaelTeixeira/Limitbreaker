import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:shelf/shelf.dart';

import '../accounts/account_store.dart';
import '../auth/google_token_verifier.dart';
import '../friends/friend_code.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Exclusão de conta: `DELETE /me` (com senha) e `DELETE /admin/users/<id>`.
class AccountRoutes {
  AccountRoutes({
    required this.store,
    this.googleVerifier,
    AttemptLimiter? limiter,
  }) : limiter = limiter ?? AttemptLimiter(max: 5);

  final AccountStore store;
  final GoogleIdTokenVerifier? googleVerifier;

  /// 5 tentativas por hora por conta (em memória), contando as que falham.
  final AttemptLimiter limiter;

  Future<Response> deleteMe(Request request) async {
    final session = await _session(request);
    if (session == null) return _unauthorized();
    if (!limiter.tryAcquire(session.userId)) {
      return apiError(
        429,
        'rate_limited',
        'Muitas tentativas. Tente novamente mais tarde.',
      );
    }
    final body = await _confirmation(request);
    final hash = await store.passwordHash(session.userId);
    if (hash != null && hash.isNotEmpty) {
      final password = body?['password'];
      if (password is! String || password.isEmpty || password.length > 128) {
        return apiError(
          422,
          'validation_failed',
          'Confira os campos informados.',
          fields: {'password': 'Informe sua senha.'},
        );
      }
      if (!BCrypt.checkpw(password, hash)) {
        return apiError(403, 'invalid_password', 'Senha incorreta.');
      }
    } else {
      final idToken = body?['idToken'];
      if (idToken is! String || idToken.isEmpty || idToken.length > 8192) {
        return apiError(
          422,
          'validation_failed',
          'Confira os campos informados.',
          fields: {'idToken': 'Informe o token Google.'},
        );
      }
      final verifier = googleVerifier;
      if (verifier == null) {
        return apiError(503, 'google_unavailable', 'Google indisponível.');
      }
      try {
        final identity = await verifier.verify(idToken, requireRecent: true);
        final sub = await store.googleSubForUser(session.userId);
        if (sub == null || sub != identity.sub) {
          return apiError(
            403,
            'invalid_google_token',
            'Token Google inválido.',
          );
        }
      } on InvalidGoogleToken {
        return apiError(403, 'invalid_google_token', 'Token Google inválido.');
      } on GoogleUnavailable {
        return apiError(503, 'google_unavailable', 'Google indisponível.');
      }
    }
    try {
      await store.deleteSelf(session);
    } on AccountException catch (e) {
      return _failure(e);
    }
    return Response(204, headers: apiHeaders);
  }

  Future<Response> deleteUser(Request request, String id) async {
    final session = await _session(request);
    if (session == null) return _unauthorized();
    if (!session.isAdministrator || !session.isActive) {
      return apiError(
        403,
        'forbidden',
        'Apenas administradores podem fazer isso.',
      );
    }
    if (!_uuid.hasMatch(id)) return _notFound();
    try {
      await store.deleteByAdmin(
        adminUserId: session.userId,
        targetUserId: id.toLowerCase(),
      );
    } on AccountException catch (e) {
      return _failure(e);
    }
    return Response(204, headers: apiHeaders);
  }

  Future<AccountSession?> _session(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;
    return store.sessionForToken(header.substring(7));
  }

  Future<Map<String, dynamic>?> _confirmation(Request request) async {
    final raw = await request.readAsString();
    if (raw.length > 12288) return null;
    try {
      final body = jsonDecode(raw);
      return body is Map<String, dynamic> ? body : null;
    } on FormatException {
      return null;
    }
  }

  Response _failure(AccountException e) => switch (e.failure) {
    AccountFailure.notFound => _notFound(),
    AccountFailure.lastAdmin => apiError(
      409,
      'last_admin',
      'Não é possível excluir o último administrador ativo.',
    ),
    AccountFailure.cannotDeleteAdmin => apiError(
      409,
      'cannot_delete_admin',
      'Contas administradoras não podem ser excluídas por aqui.',
    ),
    AccountFailure.useSelfDelete => apiError(
      409,
      'use_self_delete',
      'Para excluir a própria conta, use a exclusão de conta.',
    ),
  };

  Response _unauthorized() =>
      apiError(401, 'unauthorized', 'Acesso não autorizado.');

  Response _notFound() =>
      apiError(404, 'user_not_found', 'Conta não encontrada.');
}
