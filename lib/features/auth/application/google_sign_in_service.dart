import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/google_oauth_config.dart';

/// Falha do plugin do Google que não é cancelamento do usuário.
class GoogleSignInFailure implements Exception {
  const GoogleSignInFailure();
}

/// Obtém ID tokens do Google. Na web o token chega pelo botão oficial
/// renderizado (`tokens`); no Android, por [authenticate].
class GoogleSignInService {
  GoogleSignInService();

  Future<void>? _init;

  /// A web só emite tokens pelo botão oficial do Google Identity Services.
  bool get usesRenderedButton => kIsWeb;

  /// Inicializa o plugin uma única vez. Web: `clientId`; Android: o ID Web
  /// como `serverClientId` (o token sai com `aud` = ID Web).
  Future<void> ensureInitialized() => _init ??= _initialize();

  Future<void> _initialize() async {
    try {
      await GoogleSignIn.instance.initialize(
        clientId: kIsWeb ? GoogleOAuthConfig.webClientId : null,
        serverClientId: kIsWeb ? null : GoogleOAuthConfig.webClientId,
      );
    } on Object {
      _init = null;
      rethrow;
    }
  }

  /// ID tokens emitidos pelo botão da web.
  Stream<String> get tokens => GoogleSignIn.instance.authenticationEvents
      .where((event) => event is GoogleSignInAuthenticationEventSignIn)
      .map(
        (event) => (event as GoogleSignInAuthenticationEventSignIn)
            .user
            .authentication
            .idToken,
      )
      .where((token) => token != null && token.isNotEmpty)
      .cast<String>();

  /// Fluxo nativo (Android). Devolve `null` se o usuário cancelar e lança
  /// [GoogleSignInFailure] nas demais falhas.
  Future<String?> authenticate() async {
    try {
      await ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) throw const GoogleSignInFailure();
      return token;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const GoogleSignInFailure();
    } on GoogleSignInFailure {
      rethrow;
    } on Object {
      throw const GoogleSignInFailure();
    }
  }

  /// Limpa a conta Google escolhida no aparelho (ao sair/excluir).
  Future<void> signOut() async {
    try {
      await ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } on Object {
      // Sem sessão Google local para limpar; a sessão do app é encerrada à parte.
    }
  }
}

final googleSignInServiceProvider = Provider<GoogleSignInService>(
  (ref) => GoogleSignInService(),
);
