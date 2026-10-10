import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../application/friends_providers.dart';
import '../domain/friends_domain.dart';

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Cartão de erro com "Tentar novamente".
class RetryCard extends StatelessWidget {
  const RetryCard({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onRetry,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}

/// Convite recebido (ACEITAR/RECUSAR) ou enviado (aguardando).
class InviteTile extends ConsumerWidget {
  const InviteTile({super.key, required this.invite});
  final FriendInvite invite;

  Future<void> _answer(
    BuildContext context,
    WidgetRef ref,
    Future<String?> Function(FriendsActions) action,
    String success,
  ) async {
    final error = await action(ref.read(friendsActionsProvider));
    if (context.mounted) showSnack(context, error ?? success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = invite.displayName.isEmpty
        ? invite.username
        : invite.displayName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
              invite.received
                  ? 'Quer entrar no seu círculo'
                  : 'Convite enviado · aguardando aceite',
            ),
            if (invite.received)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => _answer(
                      context,
                      ref,
                      (a) => a.decline(invite.id),
                      'Convite de $name recusado.',
                    ),
                    child: const Text('RECUSAR'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => _answer(
                      context,
                      ref,
                      (a) => a.accept(invite.id),
                      '$name entrou no seu círculo.',
                    ),
                    child: const Text('ACEITAR'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Folha do sino: lista de convites pendentes.
Future<void> showInvitesSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.carbon,
      builder: (_) => const SafeArea(child: _InvitesSheet()),
    );

class _InvitesSheet extends ConsumerWidget {
  const _InvitesSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invites = ref.watch(pendingInvitesPollingProvider);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SectionHeading('Convites', eyebrow: 'Notificações'),
        const SizedBox(height: 12),
        invites.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => RetryCard(
            message: 'Não foi possível carregar os convites.',
            onRetry: () => ref.invalidate(pendingInvitesPollingProvider),
          ),
          data: (items) {
            final received = items.where((i) => i.received).toList();
            if (received.isEmpty) {
              return const Card(
                child: ListTile(
                  leading: Icon(Icons.notifications_none),
                  title: Text('Nenhum convite pendente'),
                ),
              );
            }
            return Column(
              children: [for (final i in received) InviteTile(invite: i)],
            );
          },
        ),
      ],
    );
  }
}

/// Folha "Adicionar amigo": QR e código reais, colar código e enviar.
Future<void> showAddFriendSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.carbon,
      builder: (_) => const SafeArea(child: _AddFriendSheet()),
    );

class _AddFriendSheet extends ConsumerStatefulWidget {
  const _AddFriendSheet();
  @override
  ConsumerState<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends ConsumerState<_AddFriendSheet> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    final error = await ref
        .read(friendsActionsProvider)
        .sendRequest(_controller.text);
    if (!mounted) return;
    setState(() => _sending = false);
    showSnack(context, error ?? 'Convite enviado.');
    if (error == null) Navigator.of(context).pop();
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) showSnack(context, 'Código copiado.');
  }

  @override
  Widget build(BuildContext context) {
    final code = ref.watch(friendCodeProvider);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading('Adicionar amigo', eyebrow: 'Seu código'),
          const SizedBox(height: 18),
          code.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => RetryCard(
              message: 'Não foi possível carregar seu código.',
              onRetry: () => ref.invalidate(friendCodeProvider),
            ),
            data: (value) => Column(
              children: [
                Semantics(
                  label: 'QR code do seu código de amigo $value',
                  image: true,
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    color: AppColors.bone,
                    child: QrImageView(
                      data: value,
                      size: 160,
                      backgroundColor: AppColors.bone,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SelectableText(
                      value,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar código',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => _copy(value),
                      icon: const Icon(Icons.copy),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Colar código'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _sending ? null : _send,
            child: const Text('ENVIAR CONVITE'),
          ),
        ],
      ),
    );
  }
}
