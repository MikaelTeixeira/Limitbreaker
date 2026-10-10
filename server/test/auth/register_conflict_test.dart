import 'package:limit_breaker_local_api/auth/register_conflict.dart';
import 'package:test/test.dart';

/// Garante que só violações de unicidade viram conflito de cadastro.
void main() {
  test('e-mail duplicado identifica o campo email', () {
    expect(registerConflictField('23505', 'app_profiles_email_key'), 'email');
  });

  test('usuário duplicado identifica o campo username', () {
    expect(registerConflictField('23505', 'users_username_key'), 'username');
  });

  test('unicidade desconhecida ainda é conflito sem campo', () {
    expect(registerConflictField('23505', 'outra_chave'), 'unknown');
  });

  test('erros que não são unicidade não são conflito', () {
    expect(registerConflictField('23514', 'app_profiles_age_check'), isNull);
    expect(registerConflictField('42P01', null), isNull);
    expect(registerConflictField(null, null), isNull);
  });
}
