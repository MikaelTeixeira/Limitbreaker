import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../../friends/application/friends_providers.dart';
import '../domain/chat_domain.dart';

/// Conversas (diretas e grupos) por última mensagem; erros chegam à tela.
final conversationsProvider =
    FutureProvider.autoDispose<List<ChatConversationView>>((ref) async {
      final items = await LocalApi.instance.listConversations();
      return [for (final item in items) ChatConversationView.fromJson(item)];
    });

/// Total de mensagens não lidas (selo da AppBar de Amigos).
final totalUnreadProvider = Provider.autoDispose<int>(
  (ref) =>
      ref
          .watch(conversationsProvider)
          .value
          ?.fold<int>(0, (sum, c) => sum + c.unreadCount) ??
      0,
);

/// Id (minúsculo) do perfil do usuário, para saber quais mensagens são dele.
final myProfileIdProvider = FutureProvider.autoDispose<String>(
  (ref) async =>
      (await ref.watch(friendsDataProvider.future)).me.profileId.toLowerCase(),
);

/// Ações de conversa; devolvem `null` em sucesso ou a mensagem de erro.
class ChatActions {
  const ChatActions(this._ref);
  final Ref _ref;

  void _refresh() => _ref.invalidate(conversationsProvider);

  /// Abre/cria a conversa direta; devolve o id ou lança [ChatActionError].
  Future<String> openDirect(String friendProfileId) async {
    try {
      final json = await LocalApi.instance.openDirectConversation(
        friendProfileId,
      );
      _refresh();
      return '${json['id']}';
    } on LocalApiException catch (e) {
      throw ChatActionError(chatErrorMessage(e.code));
    } catch (_) {
      throw ChatActionError(chatErrorMessage(null));
    }
  }

  Future<String> createGroup(String title, List<String> memberIds) async {
    final normalized = normalizeGroupTitle(title);
    if (normalized == null || !isValidGroupSelection(memberIds.length)) {
      throw ChatActionError(chatErrorMessage('validation_failed'));
    }
    try {
      final json = await LocalApi.instance.createGroupConversation(
        normalized,
        memberIds,
      );
      _refresh();
      return '${json['id']}';
    } on LocalApiException catch (e) {
      throw ChatActionError(chatErrorMessage(e.code));
    } catch (_) {
      throw ChatActionError(chatErrorMessage(null));
    }
  }

  Future<String?> _run(Future<void> Function() action) async {
    try {
      await action();
      _refresh();
      return null;
    } on LocalApiException catch (e) {
      return chatErrorMessage(e.code);
    } catch (_) {
      return chatErrorMessage(null);
    }
  }

  Future<String?> addMembers(String conversationId, List<String> ids) =>
      _run(() => LocalApi.instance.addConversationMembers(conversationId, ids));

  Future<String?> removeMember(String conversationId, String profileId) => _run(
    () => LocalApi.instance.removeConversationMember(conversationId, profileId),
  );
}

final chatActionsProvider = Provider<ChatActions>(ChatActions.new);

/// Erro de ação já com mensagem pronta para o usuário.
class ChatActionError implements Exception {
  const ChatActionError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Estado de uma conversa aberta: paginação, envio e polling (5 s).
/// Pertence à tela: chame [dispose] para cancelar o timer.
class ChatThreadController extends ChangeNotifier {
  ChatThreadController(
    this.conversationId, {
    LocalApi? api,
    this.pollInterval = const Duration(seconds: 5),
  }) : _api = api ?? LocalApi.instance;

  final String conversationId;
  final Duration pollInterval;
  final LocalApi _api;

  /// Ordem cronológica (mais recente por último).
  final List<ChatMessageView> messages = [];
  bool loading = true;
  bool loadingMore = false;
  bool sending = false;

  /// Falha ao carregar a conversa (tentar novamente).
  String? loadError;

  /// Erro da última ação (envio, apagar, paginar).
  String? actionError;

  /// 409 not_friends: amizade acabou; a conversa fica só leitura.
  bool notFriends = false;

  /// Cursor para mensagens anteriores; nulo quando não há mais.
  DateTime? olderCursor;
  Timer? _timer;
  bool _disposed = false;
  bool _polling = false;

  bool get hasOlder => olderCursor != null;

  void start() {
    _load();
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => poll());
  }

  Future<void> retry() {
    loading = true;
    loadError = null;
    _notify();
    return _load();
  }

  Future<void> _load() async {
    try {
      final page = await _fetch();
      messages
        ..clear()
        ..addAll(page.$1);
      olderCursor = page.$2;
      loadError = null;
    } on LocalApiException catch (e) {
      loadError = chatErrorMessage(e.code);
    } catch (_) {
      loadError = chatErrorMessage(null);
    }
    loading = false;
    _notify();
  }

  Future<(List<ChatMessageView>, DateTime?)> _fetch({DateTime? before}) async {
    final body = await _api.listMessages(conversationId, before: before);
    final items = [
      for (final m in (body['items'] as List))
        ChatMessageView.fromJson(Map<String, dynamic>.from(m as Map)),
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return (items, DateTime.tryParse('${body['next_before']}')?.toLocal());
  }

  /// Atualiza as mensagens recentes sem perder as anteriores já carregadas.
  /// Falhas de polling são ignoradas de propósito: a próxima rodada tenta de
  /// novo e ações do usuário têm erro próprio.
  Future<void> poll() async {
    if (_polling || loading || loadingMore || sending || _disposed) return;
    _polling = true;
    try {
      final page = await _fetch();
      messages.removeWhere(
        (m) =>
            page.$1.isEmpty || !m.createdAt.isBefore(page.$1.first.createdAt),
      );
      messages.addAll(page.$1);
      if (page.$2 == null) olderCursor = null;
      _notify();
    } on Exception {
      // Mantém o estado atual até o próximo ciclo.
    } finally {
      _polling = false;
    }
  }

  Future<void> loadOlder() async {
    final cursor = olderCursor;
    if (cursor == null || loadingMore) return;
    loadingMore = true;
    actionError = null;
    _notify();
    try {
      final page = await _fetch(before: cursor);
      final known = {for (final m in messages) m.id};
      messages.insertAll(0, page.$1.where((m) => !known.contains(m.id)));
      olderCursor = page.$2;
    } on LocalApiException catch (e) {
      actionError = chatErrorMessage(e.code);
    } catch (_) {
      actionError = chatErrorMessage(null);
    }
    loadingMore = false;
    _notify();
  }

  /// Envia; devolve `true` se enviou (a tela limpa o campo).
  Future<bool> send(String raw) async {
    final text = normalizeMessageBody(raw);
    if (text == null || sending || notFriends) return false;
    sending = true;
    actionError = null;
    _notify();
    var ok = false;
    try {
      final json = await _api.sendMessage(conversationId, text);
      final message = ChatMessageView.fromJson(json);
      if (messages.every((m) => m.id != message.id)) messages.add(message);
      ok = true;
    } on LocalApiException catch (e) {
      if (e.code == 'not_friends') notFriends = true;
      actionError = chatErrorMessage(e.code);
    } catch (_) {
      actionError = chatErrorMessage(null);
    }
    sending = false;
    _notify();
    return ok;
  }

  Future<void> delete(ChatMessageView message) async {
    actionError = null;
    try {
      await _api.deleteChatMessage(message.id);
      messages.removeWhere((m) => m.id == message.id);
    } on LocalApiException catch (e) {
      actionError = chatErrorMessage(e.code);
      if (e.code == 'message_not_found') {
        messages.removeWhere((m) => m.id == message.id);
      }
    } catch (_) {
      actionError = chatErrorMessage(null);
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
