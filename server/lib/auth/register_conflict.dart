/// Classifica um erro do PostgreSQL ocorrido no cadastro.
///
/// Retorna `email`, `username` ou `unknown` para violação de unicidade
/// (SQLSTATE 23505) e `null` para qualquer outro erro, que não deve ser
/// reportado ao app como "conta já existe".
String? registerConflictField(String? sqlState, String? constraintName) {
  if (sqlState != '23505') return null;
  final name = constraintName ?? '';
  if (name.contains('email')) return 'email';
  if (name.contains('username')) return 'username';
  return 'unknown';
}
