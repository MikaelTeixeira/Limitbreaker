// Regras puras do login com Google (mensagens e destino após o login).

/// Para onde levar o usuário depois de autenticar com o Google.
enum GoogleLoginDestination { admin, onboarding, home }

/// Resposta de `POST /auth/google` já interpretada.
class GoogleLoginOutcome {
  const GoogleLoginOutcome({
    required this.isAdministrator,
    required this.isNewAccount,
    required this.onboardingComplete,
  });

  factory GoogleLoginOutcome.fromJson(Map<String, dynamic> json) =>
      GoogleLoginOutcome(
        isAdministrator: json['user_type'] == 'administrator',
        isNewAccount: json['isNewAccount'] == true,
        // Ausente é tratado como pendente: o onboarding só pede o que falta.
        onboardingComplete: json['onboardingComplete'] == true,
      );

  final bool isAdministrator;
  final bool isNewAccount;
  final bool onboardingComplete;

  GoogleLoginDestination get destination => googleLoginDestination(
    isAdministrator: isAdministrator,
    isNewAccount: isNewAccount,
    onboardingComplete: onboardingComplete,
  );
}

/// Administrador vai ao painel; conta nova ou sem onboarding completo vai ao
/// onboarding de conta existente; os demais, ao início.
GoogleLoginDestination googleLoginDestination({
  required bool isAdministrator,
  required bool isNewAccount,
  required bool onboardingComplete,
}) {
  if (isAdministrator) return GoogleLoginDestination.admin;
  if (isNewAccount || !onboardingComplete) {
    return GoogleLoginDestination.onboarding;
  }
  return GoogleLoginDestination.home;
}

/// Rota correspondente ao destino.
String googleLoginRoute(GoogleLoginDestination destination) =>
    switch (destination) {
      GoogleLoginDestination.admin => '/admin',
      GoogleLoginDestination.onboarding => '/onboarding',
      GoogleLoginDestination.home => '/home',
    };

/// Mensagem em português por `code` da API (nunca texto cru do servidor).
String googleLoginErrorMessage(String? code) => switch (code) {
  'invalid_google_token' =>
    'Não foi possível validar sua conta Google. Tente novamente.',
  'account_disabled' => 'Esta conta está desativada.',
  'validation_failed' =>
    'Não foi possível concluir o login com o Google. Tente novamente.',
  'rate_limited' => 'Muitas tentativas. Aguarde um pouco e tente de novo.',
  'google_unavailable' =>
    'O login com o Google está indisponível no momento. Tente mais tarde.',
  _ => 'Não foi possível entrar com o Google. Tente novamente.',
};

/// Falha do próprio plugin do Google (diferente de erro da API).
const googleSignInFailedMessage =
    'Não foi possível abrir o login do Google. Tente novamente.';
