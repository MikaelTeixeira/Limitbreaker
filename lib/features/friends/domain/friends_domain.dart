import '../../ranking/domain/official_ranking.dart';

/// Amigo (ou o próprio usuário) com a atividade dos últimos 30 dias.
class FriendEntry {
  const FriendEntry({
    required this.profileId,
    required this.displayName,
    required this.username,
    required this.workoutsLast30Days,
    required this.streakDays,
    this.lastWorkoutAt,
    this.totalScore = 0,
    this.stage,
    this.achievementsUnlocked = 0,
  });

  factory FriendEntry.fromJson(Map<String, dynamic> json) => FriendEntry(
    profileId: '${json['profileId']}',
    displayName: '${json['displayName'] ?? ''}',
    username: '${json['username'] ?? ''}',
    workoutsLast30Days: (json['workoutsLast30Days'] as num?)?.toInt() ?? 0,
    streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
    lastWorkoutAt: json['lastWorkoutAt'] == null
        ? null
        : DateTime.tryParse('${json['lastWorkoutAt']}'),
    totalScore: (json['totalScore'] as num?)?.toDouble() ?? 0,
    stage: json['stage'] is Map ? StageInfo.fromJson(json['stage']) : null,
    achievementsUnlocked: (json['achievementsUnlocked'] as num?)?.toInt() ?? 0,
  );

  final String profileId;
  final String displayName;
  final String username;
  final int workoutsLast30Days;
  final int streakDays;
  final DateTime? lastWorkoutAt;

  /// Pontuação oficial (0 quando o servidor ainda não envia).
  final double totalScore;
  final StageInfo? stage;
  final int achievementsUnlocked;
}

/// Convite pendente.
class FriendInvite {
  const FriendInvite({
    required this.id,
    required this.received,
    required this.displayName,
    required this.username,
  });

  factory FriendInvite.fromJson(Map<String, dynamic> json) => FriendInvite(
    id: '${json['id']}',
    received: json['direction'] == 'received',
    displayName: '${json['displayName'] ?? ''}',
    username: '${json['username'] ?? ''}',
  );

  final String id;
  final bool received;
  final String displayName;
  final String username;
}

/// Posição de uma pessoa no ranking provisório entre amigos.
class RankedFriend {
  const RankedFriend({
    required this.position,
    required this.entry,
    required this.isMe,
  });
  final int position;
  final FriendEntry entry;
  final bool isMe;
}

/// Ordena por treinos nos últimos 30 dias, desempate por sequência (ambos
/// decrescentes); empate total mantém a ordem de entrada ([me] primeiro).
/// Posições sequenciais a partir de 1.
List<RankedFriend> rankFriends(FriendEntry me, List<FriendEntry> friends) {
  final all = [(me, true), for (final f in friends) (f, false)];
  final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])];
  indexed.sort((a, b) {
    final byWorkouts = b.$2.$1.workoutsLast30Days.compareTo(
      a.$2.$1.workoutsLast30Days,
    );
    if (byWorkouts != 0) return byWorkouts;
    final byStreak = b.$2.$1.streakDays.compareTo(a.$2.$1.streakDays);
    return byStreak != 0 ? byStreak : a.$1.compareTo(b.$1);
  });
  return [
    for (var i = 0; i < indexed.length; i++)
      RankedFriend(
        position: i + 1,
        entry: indexed[i].$2.$1,
        isMe: indexed[i].$2.$2,
      ),
  ];
}

/// Ranking OFICIAL entre amigos: pontuação total decrescente, desempate por
/// sequência; empate total mantém a ordem de entrada ([me] primeiro).
List<RankedFriend> rankFriendsOfficial(
  FriendEntry me,
  List<FriendEntry> friends,
) {
  final all = [(me, true), for (final f in friends) (f, false)];
  final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])];
  indexed.sort((a, b) {
    final byScore = b.$2.$1.totalScore.compareTo(a.$2.$1.totalScore);
    if (byScore != 0) return byScore;
    final byStreak = b.$2.$1.streakDays.compareTo(a.$2.$1.streakDays);
    return byStreak != 0 ? byStreak : a.$1.compareTo(b.$1);
  });
  return [
    for (var i = 0; i < indexed.length; i++)
      RankedFriend(
        position: i + 1,
        entry: indexed[i].$2.$1,
        isMe: indexed[i].$2.$2,
      ),
  ];
}

final _friendCodeFormat = RegExp(r'^LB-[A-HJKMNP-Z2-9]{8}$');

/// Normaliza (trim + maiúsculas) e valida o formato do servidor; `null` se
/// inválido. Evita gastar tentativas do limite de 20/hora com erro de digitação.
String? normalizeFriendCode(String raw) {
  final code = raw.trim().toUpperCase();
  return _friendCodeFormat.hasMatch(code) ? code : null;
}

/// Mensagem em português para cada código de erro da API de amigos.
String friendErrorMessage(String? code) => switch (code) {
  'validation_failed' => 'Código inválido. Confira e tente novamente.',
  'code_not_found' => 'Nenhum usuário encontrado com esse código.',
  'self_request' => 'Você não pode enviar convite para si mesmo.',
  'already_friends' => 'Vocês já são amigos.',
  'request_pending' => 'Já existe um convite pendente com essa pessoa.',
  'friend_limit_reached' => 'Limite de amigos atingido.',
  'request_not_found' => 'Este convite não existe mais.',
  'friend_not_found' => 'Este amigo já não está na sua lista.',
  'unauthorized' => 'Sua sessão expirou. Entre novamente.',
  'rate_limited' => 'Muitas tentativas. Aguarde um pouco e tente de novo.',
  _ => 'Não foi possível concluir a ação. Tente novamente.',
};
