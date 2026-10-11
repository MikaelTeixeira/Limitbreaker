/// Palavra que o usuário precisa digitar para confirmar a exclusão da conta.
const accountDeletionConfirmWord = 'EXCLUIR';

/// Indica se a confirmação digitada habilita a exclusão (ignora caixa e espaços
/// nas pontas).
bool isAccountDeletionConfirmed({
  required String password,
  required String confirmWord,
}) =>
    password.isNotEmpty &&
    confirmWord.trim().toUpperCase() == accountDeletionConfirmWord;

/// Confirmação da exclusão de conta Google (sem senha): só a palavra.
bool isGoogleAccountDeletionConfirmed(String confirmWord) =>
    confirmWord.trim().toUpperCase() == accountDeletionConfirmWord;

/// Como a exclusão é confirmada: senha ou reautenticação com o Google.
enum AccountDeletionMode { password, google }

/// Lê `has_password` de `GET /me`; `null` se ausente ou de tipo inesperado.
bool? hasPasswordFromProfile(Map<String, dynamic> profile) {
  final value = profile['has_password'];
  return value is bool ? value : null;
}

/// Decide o modo a partir de `has_password` (de `/me`). Só se esse dado não
/// estiver disponível, quem entrou pelo Google é tratado como conta sem senha;
/// o 422 do servidor ainda corrige o modo como rede de segurança.
AccountDeletionMode accountDeletionMode({
  bool? hasPassword,
  required bool signedInWithGoogle,
}) {
  if (hasPassword != null) {
    return hasPassword
        ? AccountDeletionMode.password
        : AccountDeletionMode.google;
  }
  return signedInWithGoogle
      ? AccountDeletionMode.google
      : AccountDeletionMode.password;
}

/// Modo indicado por um 422 `validation_failed` (campo exigido pelo servidor);
/// `null` se o erro não diz.
AccountDeletionMode? accountDeletionModeFromFields(Set<String> fields) {
  if (fields.contains('idToken')) return AccountDeletionMode.google;
  if (fields.contains('password')) return AccountDeletionMode.password;
  return null;
}

/// Mensagem em português para uma falha ao excluir a própria conta.
///
/// Usa apenas o [code] da API; nunca repassa texto cru do servidor.
String selfDeletionErrorMessage(String? code) => switch (code) {
  'invalid_password' => 'Senha incorreta. Confira e tente novamente.',
  'last_admin' =>
    'Esta é a única conta de administrador. Promova outra conta antes de excluir.',
  'rate_limited' => 'Muitas tentativas. Aguarde um pouco e tente novamente.',
  'validation_failed' => 'Informe sua senha para continuar.',
  'unauthorized' => 'Sua sessão expirou. Entre novamente para continuar.',
  'invalid_google_token' =>
    'Não foi possível confirmar sua identidade com o Google. Entre com a mesma conta Google e tente de novo.',
  'google_unavailable' =>
    'O Google está indisponível no momento. Tente mais tarde.',
  _ => 'Não foi possível excluir a conta agora. Tente novamente mais tarde.',
};

/// Mensagem em português para uma falha ao excluir uma conta pelo painel admin.
String adminDeletionErrorMessage(String? code) => switch (code) {
  'cannot_delete_admin' =>
    'Contas de administrador não podem ser excluídas por aqui.',
  'use_self_delete' =>
    'Para excluir a própria conta, use a opção no seu perfil.',
  'not_found' => 'Conta não encontrada. A lista será atualizada.',
  'rate_limited' => 'Muitas tentativas. Aguarde um pouco e tente novamente.',
  _ => 'Não foi possível excluir a conta agora. Tente novamente mais tarde.',
};
