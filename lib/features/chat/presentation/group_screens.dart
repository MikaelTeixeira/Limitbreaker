import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../friends/application/friends_providers.dart';
import '../../friends/domain/friends_domain.dart';
import '../../friends/presentation/friends_widgets.dart';
import '../application/chat_providers.dart';
import '../domain/chat_domain.dart';

/// Lista de amigos com seleção múltipla (máx. 19 além de você).
class _FriendPicker extends StatelessWidget {
  const _FriendPicker({
    required this.friends,
    required this.selected,
    required this.onToggle,
  });
  final List<FriendEntry> friends;
  final Set<String> selected;
  final void Function(String id, bool value) onToggle;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final f in friends)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.displayName.isEmpty ? f.username : f.displayName),
          value: selected.contains(f.profileId.toLowerCase()),
          onChanged: (v) => onToggle(f.profileId.toLowerCase(), v ?? false),
        ),
    ],
  );
}

/// Criar grupo: título 2..60 e de 1 a 19 amigos.
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});
  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _title = TextEditingController();
  final _selected = <String>{};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_saving) return;
    if (normalizeGroupTitle(_title.text) == null) {
      setState(() => _error = 'O título deve ter de 2 a 60 caracteres.');
      return;
    }
    if (!isValidGroupSelection(_selected.length)) {
      setState(
        () => _error = 'Selecione de 1 a ${maxGroupMembers - 1} amigos.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(chatActionsProvider)
          .createGroup(_title.text, _selected.toList());
      if (mounted) context.pushReplacement('/chats/$id');
    } on ChatActionError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(friendsDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('NOVO GRUPO')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          TextField(
            controller: _title,
            maxLength: maxGroupTitleChars,
            decoration: const InputDecoration(labelText: 'Título do grupo'),
          ),
          const SizedBox(height: 8),
          Text(
            'Amigos (${_selected.length}/${maxGroupMembers - 1})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          friends.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => RetryCard(
              message: 'Não foi possível carregar seus amigos.',
              onRetry: () => ref.invalidate(friendsDataProvider),
            ),
            data: (data) => data.friends.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Adicione amigos para criar um grupo.'),
                  )
                : _FriendPicker(
                    friends: data.friends,
                    selected: _selected,
                    onToggle: (id, value) => setState(() {
                      if (!value) {
                        _selected.remove(id);
                      } else if (_selected.length < maxGroupMembers - 1) {
                        _selected.add(id);
                      }
                    }),
                  ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _saving ? null : _create,
            child: const Text('CRIAR GRUPO'),
          ),
        ],
      ),
    );
  }
}

/// Detalhes do grupo: membros, adicionar, remover e sair.
class GroupDetailsScreen extends ConsumerStatefulWidget {
  const GroupDetailsScreen({super.key, required this.conversationId});
  final String conversationId;
  @override
  ConsumerState<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen> {
  bool _busy = false;

  Future<void> _run(Future<String?> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, error ?? success);
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(ChatMemberView member) async {
    if (!await _confirm(
      'Remover membro?',
      '${member.displayName} sai do grupo.',
      'Remover',
    )) {
      return;
    }
    await _run(
      () => ref
          .read(chatActionsProvider)
          .removeMember(widget.conversationId, member.profileId),
      '${member.displayName} foi removido.',
    );
  }

  Future<void> _leave(String me) async {
    if (!await _confirm(
      'Sair do grupo?',
      'Você deixa de receber as mensagens.',
      'Sair',
    )) {
      return;
    }
    final error = await ref
        .read(chatActionsProvider)
        .removeMember(widget.conversationId, me);
    if (!mounted) return;
    if (error != null) {
      showSnack(context, error);
      return;
    }
    context.go('/chats');
  }

  Future<void> _add(ChatConversationView group) async {
    final data = await ref.read(friendsDataProvider.future);
    final memberIds = {for (final m in group.members) m.profileId};
    final candidates = [
      for (final f in data.friends)
        if (!memberIds.contains(f.profileId.toLowerCase())) f,
    ];
    if (!mounted) return;
    if (candidates.isEmpty) {
      showSnack(context, 'Todos os seus amigos já estão no grupo.');
      return;
    }
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddMembersSheet(candidates: candidates),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await _run(
      () => ref
          .read(chatActionsProvider)
          .addMembers(widget.conversationId, picked.toList()),
      'Membros adicionados.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider);
    final me = ref.watch(myProfileIdProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('GRUPO')),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: RetryCard(
            message: 'Não foi possível carregar o grupo.',
            onRetry: () => ref.invalidate(conversationsProvider),
          ),
        ),
        data: (items) {
          final group = items
              .where((c) => c.id == widget.conversationId)
              .firstOrNull;
          if (group == null) {
            return const Center(child: Text('Este grupo não existe mais.'));
          }
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                group.title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text('${group.members.length}/$maxGroupMembers membros'),
              const SizedBox(height: 12),
              // O servidor não informa quem é admin: as ações aparecem para
              // todos e um não admin recebe 403 com mensagem clara.
              for (final m in group.members)
                Card(
                  child: ListTile(
                    minTileHeight: 56,
                    title: Text(
                      m.profileId == me
                          ? '${m.displayName} (você)'
                          : m.displayName,
                    ),
                    trailing: m.profileId == me
                        ? null
                        : IconButton(
                            tooltip: 'Remover ${m.displayName}',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _busy ? null : () => _remove(m),
                            icon: const Icon(Icons.person_remove_outlined),
                          ),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _busy ? null : () => _add(group),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Adicionar membros'),
              ),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _busy || me == null ? null : () => _leave(me),
                child: const Text('Sair do grupo'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AddMembersSheet extends StatefulWidget {
  const _AddMembersSheet({required this.candidates});
  final List<FriendEntry> candidates;
  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          'Adicionar membros',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        _FriendPicker(
          friends: widget.candidates,
          selected: _selected,
          onToggle: (id, v) => setState(() {
            v ? _selected.add(id) : _selected.remove(id);
          }),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.of(context).pop(_selected),
          child: const Text('ADICIONAR'),
        ),
      ],
    ),
  );
}
