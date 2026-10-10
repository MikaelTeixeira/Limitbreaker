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
