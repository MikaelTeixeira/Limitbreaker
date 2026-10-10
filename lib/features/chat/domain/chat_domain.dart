/// Modelos e regras puras do chat (contrato em docs/LOCAL_DATABASE.md).
const maxMessageChars = 2000;
const minGroupTitleChars = 2;
const maxGroupTitleChars = 60;

/// Máximo de membros por grupo, incluindo o criador.
const maxGroupMembers = 20;

class ChatMemberView {
  const ChatMemberView({required this.profileId, required this.displayName});

  factory ChatMemberView.fromJson(Map<String, dynamic> json) => ChatMemberView(
    profileId: '${json['profileId']}'.toLowerCase(),
    displayName: '${json['displayName'] ?? ''}',
  );

  final String profileId;
  final String displayName;
}

class ChatMessageView {
  const ChatMessageView({
    required this.id,
    required this.senderProfileId,
    required this.senderName,
    required this.body,
    required this.createdAt,
  });

  factory ChatMessageView.fromJson(Map<String, dynamic> json) =>
      ChatMessageView(
        id: '${json['id']}',
        senderProfileId: '${json['senderProfileId']}'.toLowerCase(),
        senderName: '${json['senderName'] ?? ''}',
        body: '${json['body'] ?? ''}',
        createdAt:
            DateTime.tryParse('${json['createdAt']}')?.toLocal() ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  final String id;
  final String senderProfileId;
  final String senderName;
  final String body;
  final DateTime createdAt;
}

class ChatConversationView {
  const ChatConversationView({
    required this.id,
    required this.isGroup,
    required this.title,
    required this.members,
    required this.unreadCount,
    required this.lastMessageAt,
    this.lastMessageBody,
    this.lastMessageSenderId,
  });

  factory ChatConversationView.fromJson(Map<String, dynamic> json) {
    final last = json['lastMessage'];
    return ChatConversationView(
      id: '${json['id']}',
      isGroup: json['kind'] == 'group',
      title: '${json['title'] ?? ''}',
      members: [
        for (final m in (json['members'] as List? ?? const []))
          ChatMemberView.fromJson(Map<String, dynamic>.from(m as Map)),
      ],
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      lastMessageAt:
          DateTime.tryParse('${json['lastMessageAt']}')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      lastMessageBody: last is Map ? '${last['body']}' : null,
      lastMessageSenderId: last is Map
          ? '${last['senderProfileId']}'.toLowerCase()
          : null,
    );
  }

  final String id;
  final bool isGroup;
  final String title;
  final List<ChatMemberView> members;
  final int unreadCount;
  final DateTime lastMessageAt;
  final String? lastMessageBody;
  final String? lastMessageSenderId;
}

/// Mensagens de um mesmo dia local, em ordem cronológica.
class ChatDayGroup {
  const ChatDayGroup({required this.day, required this.messages});
  final DateTime day;
  final List<ChatMessageView> messages;
}

/// Agrupa por dia local. Entrada em qualquer ordem; saída cronológica
/// (dias e mensagens do mais antigo para o mais recente).
List<ChatDayGroup> groupMessagesByDay(List<ChatMessageView> messages) {
  final sorted = [...messages]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final groups = <ChatDayGroup>[];
  for (final message in sorted) {
    final local = message.createdAt.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    if (groups.isNotEmpty && groups.last.day == day) {
      groups.last.messages.add(message);
    } else {
      groups.add(ChatDayGroup(day: day, messages: [message]));
    }
  }
  return groups;
}

/// Rótulo do dia: "Hoje", "Ontem" ou dd/mm/aaaa. [now] torna testável.
String dayLabel(DateTime day, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  if (day == today) return 'Hoje';
  if (day == DateTime(today.year, today.month, today.day - 1)) return 'Ontem';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(day.day)}/${two(day.month)}/${day.year}';
}

/// Texto da mensagem pronto para enviar (trim), ou `null` se vazio ou maior
/// que [maxMessageChars]. Texto puro: nada é interpretado.
String? normalizeMessageBody(String raw) {
  final text = raw.trim();
  return text.isEmpty || text.length > maxMessageChars ? null : text;
}

/// Título de grupo válido (trim, 2..60) ou `null`.
String? normalizeGroupTitle(String raw) {
  final text = raw.trim();
  return text.length < minGroupTitleChars || text.length > maxGroupTitleChars
      ? null
      : text;
}

/// Pode criar grupo com [selectedFriends] amigos (1..19; o criador é o 20º).
bool isValidGroupSelection(int selectedFriends) =>
    selectedFriends >= 1 && selectedFriends <= maxGroupMembers - 1;

/// Mensagem em português para cada código de erro da API de chat.
String chatErrorMessage(String? code) => switch (code) {
  'validation_failed' => 'Confira os dados informados e tente de novo.',
  'forbidden' => 'Apenas administradores do grupo podem fazer isso.',
  'conversation_not_found' => 'Esta conversa não existe mais.',
  'message_not_found' => 'Esta mensagem não existe mais.',
  'not_friends' => 'Só é possível conversar com amigos.',
  'direct_conversation' => 'Conversas diretas não têm membros para gerenciar.',
  'member_limit_reached' => 'O grupo atingiu o limite de 20 membros.',
  'rate_limited' => 'Muitas mensagens. Aguarde um instante.',
  'unauthorized' => 'Sua sessão expirou. Entre novamente.',
  _ => 'Não foi possível concluir a ação. Tente novamente.',
};
