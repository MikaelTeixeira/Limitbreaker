import 'package:flutter/material.dart';

import '../../../shared/data/local_api.dart';
import '../../auth/presentation/google_sign_in_button.dart';
import '../domain/account_deletion.dart';

/// Diálogo de exclusão da própria conta. Devolve `true` quando a conta foi
/// excluída e a sessão local já foi limpa.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  var _sending = false;
  String? _error;
  var _mode = AccountDeletionMode.password;

  @override
  void initState() {
    super.initState();
    _resolveMode();
  }

  /// O modo vem de `has_password` em `/me`. Se a leitura falhar, usa a marca
  /// local do login como último recurso (o 422 do servidor ainda corrige).
  Future<void> _resolveMode() async {
    bool? hasPassword;
    try {
      hasPassword = hasPasswordFromProfile(
        await LocalApi.instance.currentProfile(),
      );
    } on Object {
      hasPassword = null;
    }
    final google = hasPassword == null
        ? await LocalApi.instance.signedInWithGoogle()
        : false;
    if (!mounted) return;
    setState(
      () => _mode = accountDeletionMode(
        hasPassword: hasPassword,
        signedInWithGoogle: google,
      ),
    );
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _google => _mode == AccountDeletionMode.google;

  bool get _valid => _google
      ? isGoogleAccountDeletionConfirmed(_confirm.text)
      : isAccountDeletionConfirmed(
          password: _password.text,
          confirmWord: _confirm.text,
        );

  Future<void> _submit() =>
      _delete(() => LocalApi.instance.deleteMyAccount(_password.text));

  Future<void> _submitGoogle(String idToken) {
    if (!isGoogleAccountDeletionConfirmed(_confirm.text)) {
      _fail('Digite $accountDeletionConfirmWord para confirmar.');
      return Future.value();
    }
    return _delete(() => LocalApi.instance.deleteMyAccountWithGoogle(idToken));
  }

  Future<void> _delete(Future<void> Function() action) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context, true);
    } on LocalApiException catch (error) {
      // O servidor sabe se a conta tem senha: 422 indica o campo exigido.
      final switchTo = error.code == 'validation_failed'
          ? accountDeletionModeFromFields(error.fields)
          : null;
      if (switchTo != null && switchTo != _mode) {
        if (mounted) {
          setState(() {
            _mode = switchTo;
            _sending = false;
          });
        }
      } else {
        _fail(selfDeletionErrorMessage(error.code));
      }
    } on Object {
      _fail(selfDeletionErrorMessage(null));
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Excluir conta?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Esta ação é irreversível. Seus treinos, amigos, conversas e dados '
            'de saúde serão removidos permanentemente (LGPD).',
          ),
          const SizedBox(height: 16),
          if (_google) ...[
            Text(
              'Sua conta usa o Google. Digite a palavra abaixo e confirme com o Google.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ] else ...[
            TextField(
              controller: _password,
              enabled: !_sending,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Sua senha'),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _confirm,
            enabled: !_sending,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Digite $accountDeletionConfirmWord para confirmar',
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_google) ...[
            const SizedBox(height: 16),
            GoogleSignInButton(
              label: 'Confirmar com Google',
              enabled: _valid && !_sending,
              busy: _sending,
              onIdToken: _submitGoogle,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: TextStyle(color: scheme.error)),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: !_google && _valid && !_sending ? _submit : null,
          child: _sending
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('EXCLUIR CONTA'),
        ),
      ],
    );
  }
}
