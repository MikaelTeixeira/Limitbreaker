import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/profile/domain/account_deletion.dart';

void main() {
  test('has_password accepts only bool and overrides login method', () {
    expect(hasPasswordFromProfile({}), isNull);
    expect(hasPasswordFromProfile({'has_password': 'false'}), isNull);
    expect(hasPasswordFromProfile({'has_password': true}), true);
    expect(hasPasswordFromProfile({'has_password': false}), false);
    expect(
      accountDeletionMode(hasPassword: true, signedInWithGoogle: true),
      AccountDeletionMode.password,
    );
    expect(
      accountDeletionMode(hasPassword: false, signedInWithGoogle: false),
      AccountDeletionMode.google,
    );
    expect(
      accountDeletionMode(signedInWithGoogle: true),
      AccountDeletionMode.google,
    );
    expect(
      accountDeletionMode(signedInWithGoogle: false),
      AccountDeletionMode.password,
    );
  });

  test('422 fields select mode and Google confirmation requires the word', () {
    expect(
      accountDeletionModeFromFields({'idToken'}),
      AccountDeletionMode.google,
    );
    expect(
      accountDeletionModeFromFields({'password'}),
      AccountDeletionMode.password,
    );
    expect(
      accountDeletionModeFromFields({'password', 'idToken'}),
      AccountDeletionMode.google,
    );
    expect(accountDeletionModeFromFields({}), isNull);
    expect(isGoogleAccountDeletionConfirmed(' excluir '), true);
    expect(isGoogleAccountDeletionConfirmed('exclui'), false);
  });

  test('Google deletion errors are safe', () {
    expect(
      selfDeletionErrorMessage('invalid_google_token'),
      contains('Google'),
    );
    expect(
      selfDeletionErrorMessage('google_unavailable'),
      contains('indisponível'),
    );
    expect(
      selfDeletionErrorMessage('invalid_google_token'),
      isNot(contains('idToken')),
    );
  });
  test(
    'confirmation requires password and EXCLUIR, ignoring case and edges',
    () {
      expect(
        isAccountDeletionConfirmed(password: '', confirmWord: 'EXCLUIR'),
        isFalse,
      );
      expect(
        isAccountDeletionConfirmed(password: 'x', confirmWord: 'exclui'),
        isFalse,
      );
      expect(
        isAccountDeletionConfirmed(password: 'x', confirmWord: ' excluir '),
        isTrue,
      );
    },
  );

  test('self deletion maps every API code without exposing unknown text', () {
    expect(
      selfDeletionErrorMessage('invalid_password'),
      contains('Senha incorreta'),
    );
    expect(selfDeletionErrorMessage('last_admin'), contains('única conta'));
    expect(
      selfDeletionErrorMessage('rate_limited'),
      contains('Muitas tentativas'),
    );
    expect(
      selfDeletionErrorMessage('validation_failed'),
      contains('Informe sua senha'),
    );
    expect(
      selfDeletionErrorMessage('unauthorized'),
      contains('sessão expirou'),
    );
    expect(selfDeletionErrorMessage('secret'), isNot(contains('secret')));
  });

  test('admin deletion maps every API code without exposing unknown text', () {
    expect(
      adminDeletionErrorMessage('cannot_delete_admin'),
      contains('administrador'),
    );
    expect(
      adminDeletionErrorMessage('use_self_delete'),
      contains('própria conta'),
    );
    expect(adminDeletionErrorMessage('not_found'), contains('não encontrada'));
    expect(
      adminDeletionErrorMessage('rate_limited'),
      contains('Muitas tentativas'),
    );
    expect(adminDeletionErrorMessage('secret'), isNot(contains('secret')));
  });
}
