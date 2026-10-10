import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../chat/application/chat_providers.dart';
import '../application/friends_providers.dart';
import '../domain/friends_domain.dart';
import 'friends_widgets.dart';

class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(friendsDataProvider);
    final invites = ref.watch(friendInvitesProvider).value ?? const [];
    final unread = ref.watch(totalUnreadProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('AMIGOS'),
        actions: [
          Semantics(
            label: unread == 0
                ? 'Conversas'
                : 'Conversas, $unread não lida${unread == 1 ? '' : 's'}',
            button: true,
            excludeSemantics: true,
            child: IconButton(
              tooltip: 'Conversas',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => context.push('/chats'),
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text('$unread'),
                child: const Icon(Icons.chat_bubble_outline),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Adicionar amigo',
            onPressed: () => showAddFriendSheet(context),
            icon: const Icon(Icons.person_add_alt),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (invites.isNotEmpty) ...[
            const SectionHeading('Convites', eyebrow: 'Aguardando resposta'),
            const SizedBox(height: 12),
            for (final invite in invites) InviteTile(invite: invite),
            const SizedBox(height: 24),
          ],
          const SectionHeading(
            'Seu círculo',
            eyebrow: 'Atividade nos últimos 30 dias · ranking provisório',
          ),
          const SizedBox(height: 12),
          data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => RetryCard(
              message: 'Não foi possível carregar os amigos.',
              onRetry: () => ref.invalidate(friendsDataProvider),
            ),
            data: (value) => value.friends.isEmpty
                ? Card(
                    child: ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: const Text('Nenhum amigo ainda'),
                      subtitle: const Text(
                        'Compartilhe seu código ou cole o de um amigo.',
                      ),
                      onTap: () => showAddFriendSheet(context),
                    ),
                  )
                : Column(
                    children: [
                      for (final item in value.ranking) _FriendCard(item: item),
                    ],
                  ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.group_add_outlined, size: 36),
                  const SizedBox(height: 16),
                  Text(
                    'CONVIDE QUEM\nNÃO ACEITA FICAR PARADO.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showAddFriendSheet(context),
                    child: const Text('ADICIONAR AMIGO →'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Texto de atividade de uma pessoa do ranking de amigos.
String friendActivityLabel(FriendEntry e) =>
    '${e.workoutsLast30Days} treino${e.workoutsLast30Days == 1 ? '' : 's'} · sequência ${e.streakDays}';

class _FriendCard extends ConsumerWidget {
  const _FriendCard({required this.item});
  final RankedFriend item;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final name = item.entry.displayName;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover amigo?'),
        content: Text('$name sai do seu círculo.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await ref
        .read(friendsActionsProvider)
        .remove(item.entry.profileId);
    if (context.mounted) showSnack(context, error ?? '$name foi removido.');
  }

  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    try {
      final id = await ref
          .read(chatActionsProvider)
          .openDirect(item.entry.profileId);
      if (context.mounted) context.push('/chats/$id');
    } on ChatActionError catch (error) {
      if (context.mounted) showSnack(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = item.entry;
    final name = e.displayName.isEmpty ? e.username : e.displayName;
    return Card(
      color: item.isMe ? AppColors.graphite : null,
      shape: item.isMe
          ? RoundedRectangleBorder(
              side: const BorderSide(color: AppColors.frost),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: ListTile(
        minTileHeight: 72,
        leading: CircleAvatar(
          backgroundColor: item.isMe ? AppColors.frost : AppColors.graphite,
          foregroundColor: item.isMe ? AppColors.voidBlack : null,
          child: Text('${item.position}'),
        ),
        title: Text(
          item.isMe ? '$name (você)' : name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(friendActivityLabel(e)),
        onTap: item.isMe ? null : () => _openChat(context, ref),
        trailing: item.isMe
            ? null
            : IconButton(
                tooltip: 'Remover $name',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _remove(context, ref),
                icon: const Icon(Icons.person_remove_outlined),
              ),
      ),
    );
  }
}
