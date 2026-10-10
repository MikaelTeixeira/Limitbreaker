import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../friends/presentation/friends_widgets.dart';
import '../application/chat_providers.dart';
import '../domain/chat_domain.dart';

String _time(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Lista de conversas (diretas e grupos).
class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);
    final me = ref.watch(myProfileIdProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('CONVERSAS'),
        actions: [
          IconButton(
            tooltip: 'Criar grupo',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => context.push('/chats/new-group'),
            icon: const Icon(Icons.group_add_outlined),
          ),
        ],
      ),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: RetryCard(
            message: 'Não foi possível carregar as conversas.',
            onRetry: () => ref.invalidate(conversationsProvider),
          ),
        ),
        data: (items) => items.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    'Nenhuma conversa ainda. Toque em um amigo na tela Amigos ou crie um grupo.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  for (final c in items)
                    _ConversationTile(conversation: c, me: me),
                ],
              ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.me});
  final ChatConversationView conversation;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final preview = c.lastMessageBody == null
        ? 'Sem mensagens'
        : '${c.lastMessageSenderId == me ? 'Você: ' : ''}${c.lastMessageBody}';
    return Card(
      child: ListTile(
        minTileHeight: 72,
        leading: CircleAvatar(
          backgroundColor: AppColors.graphite,
          child: Icon(c.isGroup ? Icons.groups_outlined : Icons.person_outline),
        ),
        title: Text(
          c.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: c.unreadCount == 0
            ? null
            : Semantics(
                label: '${c.unreadCount} não lidas',
                excludeSemantics: true,
                child: Badge(label: Text('${c.unreadCount}')),
              ),
        onTap: () => context.push('/chats/${c.id}'),
      ),
    );
  }
}

/// Conversa aberta: mensagens, envio e polling enquanto a tela existe.
class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  late final ChatThreadController _controller;
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = ChatThreadController(widget.conversationId)..start();
    _controller.addListener(_onChange);
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChange)
      ..dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (await _controller.send(_input.text)) _input.clear();
  }

  Future<void> _confirmDelete(ChatMessageView message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar mensagem?'),
        content: const Text('A mensagem some para todos na conversa.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok == true) await _controller.delete(message);
  }

  @override
  Widget build(BuildContext context) {
    final conversation = ref
        .watch(conversationsProvider)
        .value
        ?.where((c) => c.id == widget.conversationId)
        .firstOrNull;
    final me = ref.watch(myProfileIdProvider).value;
    final c = _controller;
    return PopScope(
      onPopInvokedWithResult: (_, _) => ref.invalidate(conversationsProvider),
      child: Scaffold(
        appBar: AppBar(
          title: Text(conversation?.title ?? 'Conversa'),
          actions: [
            if (conversation?.isGroup ?? false)
              IconButton(
                tooltip: 'Detalhes do grupo',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () =>
                    context.push('/chats/${widget.conversationId}/details'),
                icon: const Icon(Icons.info_outline),
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _messages(c, me)),
            if (c.actionError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Text(
                  c.actionError!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            _composer(c),
          ],
        ),
      ),
    );
  }

  Widget _messages(ChatThreadController c, String? me) {
    if (c.loading) return const Center(child: CircularProgressIndicator());
    if (c.loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: RetryCard(message: c.loadError!, onRetry: c.retry),
      );
    }
    if (c.messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'Nenhuma mensagem ainda. Diga olá!',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final entries = <Widget>[
      if (c.hasOlder)
        Center(
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: c.loadingMore ? null : c.loadOlder,
            child: Text(
              c.loadingMore ? 'Carregando...' : 'Carregar anteriores',
            ),
          ),
        ),
      for (final group in groupMessagesByDay(c.messages)) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              dayLabel(group.day),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ),
        for (final m in group.messages)
          _MessageBubble(
            message: m,
            mine: m.senderProfileId == me,
            onDelete: () => _confirmDelete(m),
          ),
      ],
    ];
    return ListView(
      reverse: true,
      padding: const EdgeInsets.all(AppSpacing.md),
      children: entries.reversed.toList(),
    );
  }

  Widget _composer(ChatThreadController c) {
    if (c.notFriends) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Text('Você não é mais amigo desta pessoa.'),
        ),
      );
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: !c.sending,
                minLines: 1,
                maxLines: 4,
                maxLength: maxMessageChars,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Mensagem'),
              ),
            ),
            IconButton(
              tooltip: 'Enviar mensagem',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: c.sending ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    required this.onDelete,
  });
  final ChatMessageView message;
  final bool mine;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final author = mine ? 'Você' : message.senderName;
    final time = _time(message.createdAt);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Card(
          color: mine ? AppColors.graphite : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: '$author, $time: ${message.body}',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        author,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      // Texto puro: nunca interpretado como HTML/markdown.
                      Text(message.body),
                    ],
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(time, style: Theme.of(context).textTheme.labelSmall),
                    if (mine)
                      IconButton(
                        tooltip: 'Apagar mensagem',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline, size: 20),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
