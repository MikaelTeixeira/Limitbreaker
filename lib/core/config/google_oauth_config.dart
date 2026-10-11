/// IDs públicos do OAuth do Google (não são segredos). O segredo do cliente
/// nunca entra no app.
abstract final class GoogleOAuthConfig {
  /// Cliente Web: `clientId` na web e `serverClientId` no Android, de modo que
  /// o ID token sempre saia com `aud` igual a este ID.
  static const webClientId =
      '1087696668416-jn1bsk1f098qloie5q1jjmmoku8d64ui.apps.googleusercontent.com';

  /// Cliente Android (reconhecido pelo pacote + SHA-1 cadastrados no console).
  static const androidClientId =
      '1087696668416-eau1ikt0ilc8n9bkfl4sqijnpkh3cfm7.apps.googleusercontent.com';

  static const androidPackage = 'com.limitbreaker.limit_breaker';
}
