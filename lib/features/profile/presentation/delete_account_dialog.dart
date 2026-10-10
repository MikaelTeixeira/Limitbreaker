import 'package:flutter/material.dart';

import '../../../shared/data/local_api.dart';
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

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid => isAccountDeletionConfirmed(
    password: _password.text,
    confirmWord: _confirm.text,
  );

  Future<void> _submit() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await LocalApi.instance.deleteMyAccount(_password.text);
      if (mounted) Navigator.pop(context, true);
    } on LocalApiException catch (error) {
      _fail(selfDeletionErrorMessage(error.code));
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
          TextField(
            controller: _password,
            enabled: !_sending,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Sua senha'),
            onChanged: (_) => setState(() {}),
          ),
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
          onPressed: _valid && !_sending ? _submit : null,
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
