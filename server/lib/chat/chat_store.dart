import 'package:postgres/postgres.dart';

const maxGroupMembers = 20;

enum ChatFailure {
  /// Conversa/mensagem/membro inexistente ou sem pertencimento (mesma resposta).
  notFound,

  /// Membro comum tentando ação de administrador.
  forbidden,

  /// Alvo não é amigo (ou a amizade acabou, ao enviar).
  notFriends,

  /// Ação de grupo em conversa direta.
  directConversation,
  memberLimit,

  /// Campo inválido; ver [ChatException.field].
  invalid,
}

class ChatException implements Exception {
  const ChatException(this.failure, {this.field, this.message});
  final ChatFailure failure;
  final String? field;
  final String? message;
}

class ChatMember {
  const ChatMember({required this.profileId, required this.displayName});
  final String profileId;
  final String displayName;

  Map<String, Object?> toJson() => {
    'profileId': profileId,
    'displayName': displayName,
  };
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderProfileId,
    required this.senderName,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String senderProfileId;
  final String senderName;
  final String body;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'senderProfileId': senderProfileId,
    'senderName': senderName,
    'body': body,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class ConversationView {
  const ConversationView({
    required this.id,
    required this.kind,
    required this.title,
    required this.members,
    required this.lastMessage,
    required this.unreadCount,
    required this.lastMessageAt,
  });

  final String id;
  final String kind;
  final String title;
  final List<ChatMember> members;
  final Map<String, Object?>? lastMessage;
  final int unreadCount;
  final DateTime lastMessageAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'members': [for (final m in members) m.toJson()],
    'lastMessage': lastMessage,
    'unreadCount': unreadCount,
    'lastMessageAt': lastMessageAt.toUtc().toIso8601String(),
  };
}

/// Chat entre amigos, sempre relativo ao perfil da sessão.
class ChatStore {
  ChatStore(this._db);
  final Connection _db;

  Future<List<ConversationView>> list(String me) => _views(_db, me);

  /// Devolve a conversa direta existente (`created` falso) ou cria uma.
  Future<(ConversationView, bool)> openDirect(
    String me,
    String friendId,
  ) => _db.runTx((tx) async {
    if (!await _allFriends(tx, me, [friendId])) {
      throw const ChatException(ChatFailure.notFriends);
    }
    final key = ([me.toLowerCase(), friendId.toLowerCase()]..sort()).join(':');
    final inserted = await tx.execute(
      Sql.named(
        "insert into conversations (kind, direct_key, created_by) values ('direct', @k, @me) on conflict (direct_key) do nothing returning id::text",
      ),
      parameters: {'k': key, 'me': me},
    );
    final created = inserted.isNotEmpty;
    final id = created
        ? inserted.first[0] as String
        : (await tx.execute(
                Sql.named(
                  'select id::text from conversations where direct_key = @k',
                ),
                parameters: {'k': key},
              )).first[0]
              as String;
    if (created) {
      for (final p in [me, friendId]) {
        await tx.execute(
          Sql.named(
            'insert into conversation_members (conversation_id, profile_id) values (@c, @p)',
          ),
          parameters: {'c': id, 'p': p},
        );
      }
    }
    return ((await _views(tx, me, only: id)).first, created);
  });

  Future<ConversationView> createGroup(
    String me,
    String title,
    List<String> memberIds,
  ) => _db.runTx((tx) async {
    if (memberIds.length + 1 > maxGroupMembers) {
      throw const ChatException(ChatFailure.memberLimit);
    }
    if (!await _allFriends(tx, me, memberIds)) {
      throw const ChatException(ChatFailure.notFriends);
    }
    final conv = await tx.execute(
      Sql.named(
        "insert into conversations (kind, title, created_by) values ('group', @t, @me) returning id::text",
      ),
      parameters: {'t': title, 'me': me},
    );
    final id = conv.first[0] as String;
    for (final p in [me, ...memberIds]) {
      await tx.execute(
        Sql.named(
          'insert into conversation_members (conversation_id, profile_id, role) values (@c, @p, @r)',
        ),
        parameters: {'c': id, 'p': p, 'r': p == me ? 'admin' : 'member'},
      );
    }
    return (await _views(tx, me, only: id)).first;
  });

  /// Nulo se a conversa não existe ou [me] não é membro.
  Future<ConversationView?> conversation(String me, String id) async {
    final views = await _views(_db, me, only: id);
    return views.isEmpty ? null : views.first;
  }

  /// Mensagens mais recentes primeiro; nulo se não é membro. Marca como lida.
  Future<(List<ChatMessage>, DateTime?)?> messages(
    String me,
    String id, {
    required int limit,
    DateTime? before,
  }) => _db.runTx((tx) async {
    if (!await _isMember(tx, me, id)) return null;
    final rows = await tx.execute(
      Sql.named(
        'select m.id::text, m.sender_profile_id::text, p.display_name, m.body, m.created_at '
        'from messages m join app_profiles p on p.id = m.sender_profile_id '
        'where m.conversation_id = @c and m.deleted_at is null and (@before::timestamptz is null or m.created_at < @before::timestamptz) '
        'order by m.created_at desc, m.id desc limit @n',
      ),
      parameters: {'c': id, 'before': before, 'n': limit + 1},
    );
    await tx.execute(
      Sql.named(
        'update conversation_members set last_read_at = now() where conversation_id = @c and profile_id = @me',
      ),
      parameters: {'c': id, 'me': me},
    );
    final items = [for (final r in rows.take(limit)) _message(r)];
    return (items, rows.length > limit ? items.last.createdAt : null);
  });

  /// Nulo se não é membro. Lança [ChatException] `notFriends` em conversa
  /// direta cuja amizade acabou.
  Future<ChatMessage?> send(String me, String id, String body) => _db.runTx((
    tx,
  ) async {
    final conv = await tx.execute(
      Sql.named(
        'select c.kind, c.direct_key from conversations c join conversation_members m on m.conversation_id = c.id where c.id = @c and m.profile_id = @me',
      ),
      parameters: {'c': id, 'me': me},
    );
    if (conv.isEmpty) return null;
    if (conv.first[0] == 'direct') {
      final other = (conv.first[1] as String)
          .split(':')
          .firstWhere((p) => p != me.toLowerCase());
      if (!await _allFriends(tx, me, [other])) {
        throw const ChatException(ChatFailure.notFriends);
      }
    }
    final rows = await tx.execute(
      Sql.named(
        'insert into messages (conversation_id, sender_profile_id, body) values (@c, @me, @b) returning id::text, sender_profile_id::text, (select display_name from app_profiles where id = @me), body, created_at',
      ),
      parameters: {'c': id, 'me': me, 'b': body},
    );
    final message = _message(rows.first);
    await tx.execute(
      Sql.named('update conversations set last_message_at = @t where id = @c'),
      parameters: {'t': message.createdAt, 'c': id},
    );
    await tx.execute(
      Sql.named(
        'update conversation_members set last_read_at = @t where conversation_id = @c and profile_id = @me',
      ),
      parameters: {'t': message.createdAt, 'c': id, 'me': me},
    );
    return message;
  });

  /// Só admin de grupo; só amigos do admin. Já membros são ignorados.
  Future<ConversationView?> addMembers(
    String me,
    String id,
    List<String> profileIds,
  ) => _db.runTx((tx) async {
    final role = await _role(tx, me, id, lock: true);
    if (role == null) return null;
    await _requireAdminOfGroup(tx, id, role);
    if (!await _allFriends(tx, me, profileIds)) {
      throw const ChatException(ChatFailure.notFriends);
    }
    final current = {
      for (final r in await tx.execute(
        Sql.named(
          'select profile_id::text from conversation_members where conversation_id = @c',
        ),
        parameters: {'c': id},
      ))
        r[0] as String,
    };
    final fresh = [
      for (final p in profileIds)
        if (!current.contains(p.toLowerCase())) p,
    ];
    if (current.length + fresh.length > maxGroupMembers) {
      throw const ChatException(ChatFailure.memberLimit);
    }
    for (final p in fresh) {
      await tx.execute(
        Sql.named(
          'insert into conversation_members (conversation_id, profile_id) values (@c, @p) on conflict do nothing',
        ),
        parameters: {'c': id, 'p': p},
      );
    }
    return (await _views(tx, me, only: id)).first;
  });

  /// Admin remove outro membro; qualquer membro sai. Falso se a conversa ou
  /// o membro não existe para [me]. Se o último admin sai, o membro mais
  /// antigo vira admin; sem membros, a conversa é apagada.
  Future<bool> removeMember(String me, String id, String target) => _db.runTx((
    tx,
  ) async {
    final role = await _role(tx, me, id, lock: true);
    if (role == null) return false;
    final (kind, myRole) = role;
    if (kind == 'direct') {
      throw const ChatException(ChatFailure.directConversation);
    }
    final self = target.toLowerCase() == me.toLowerCase();
    if (!self && myRole != 'admin') {
      throw const ChatException(ChatFailure.forbidden);
    }
    final removed = await tx.execute(
      Sql.named(
        'delete from conversation_members where conversation_id = @c and profile_id = @p returning 1',
      ),
      parameters: {'c': id, 'p': target},
    );
    if (removed.isEmpty) return false;
    final left = await tx.execute(
      Sql.named(
        "select profile_id::text, role from conversation_members where conversation_id = @c order by joined_at, profile_id",
      ),
      parameters: {'c': id},
    );
    if (left.isEmpty) {
      await tx.execute(
        Sql.named('delete from conversations where id = @c'),
        parameters: {'c': id},
      );
    } else if (!left.any((r) => r[1] == 'admin')) {
      await tx.execute(
        Sql.named(
          "update conversation_members set role = 'admin' where conversation_id = @c and profile_id = @p",
        ),
        parameters: {'c': id, 'p': left.first[0]},
      );
    }
    return true;
  });

  /// Exclusão lógica; só o autor, e só enquanto é membro.
  Future<bool> deleteMessage(String me, String messageId) async {
    final rows = await _db.execute(
      Sql.named(
        'update messages m set deleted_at = now() where m.id = @id and m.sender_profile_id = @me and m.deleted_at is null '
        'and exists (select 1 from conversation_members cm where cm.conversation_id = m.conversation_id and cm.profile_id = @me) returning 1',
      ),
      parameters: {'id': messageId, 'me': me},
    );
    return rows.isNotEmpty;
  }

  Future<void> _requireAdminOfGroup(
    TxSession tx,
    String id,
    (String, String) role,
  ) async {
    if (role.$1 == 'direct') {
      throw const ChatException(ChatFailure.directConversation);
    }
    if (role.$2 != 'admin') throw const ChatException(ChatFailure.forbidden);
  }

  /// `(kind, role)` de [me] na conversa, ou nulo se não é membro.
  Future<(String, String)?> _role(
    TxSession tx,
    String me,
    String id, {
    bool lock = false,
  }) async {
    final rows = await tx.execute(
      Sql.named(
        'select c.kind, m.role from conversations c join conversation_members m on m.conversation_id = c.id where c.id = @c and m.profile_id = @me${lock ? ' for update of c' : ''}',
      ),
      parameters: {'c': id, 'me': me},
    );
    return rows.isEmpty
        ? null
        : (rows.first[0] as String, rows.first[1] as String);
  }

  Future<bool> _isMember(
    TxSession tx,
    String me,
    String id,
  ) async => (await tx.execute(
    Sql.named(
      'select 1 from conversation_members where conversation_id = @c and profile_id = @me',
    ),
    parameters: {'c': id, 'me': me},
  )).isNotEmpty;

  /// Todos os [ids] (distintos, sem [me]) são amigos de [me]; ids
  /// inexistentes contam como não amigos, sem diferenciar.
  Future<bool> _allFriends(TxSession tx, String me, List<String> ids) async {
    final distinct = {for (final i in ids) i.toLowerCase()};
    if (distinct.isEmpty || distinct.contains(me.toLowerCase())) return false;
    final rows = await tx.execute(
      Sql.named(
        'select count(*)::int from friendships where (profile_a = @me and profile_b = any(@ids:_uuid)) or (profile_b = @me and profile_a = any(@ids:_uuid))',
      ),
      parameters: {'me': me, 'ids': distinct.toList()},
    );
    return rows.first[0] == distinct.length;
  }

  ChatMessage _message(List<Object?> r) => ChatMessage(
    id: r[0] as String,
    senderProfileId: r[1] as String,
    senderName: r[2] as String,
    body: r[3] as String,
    createdAt: r[4] as DateTime,
  );

  /// Conversas de [me] (ou só [only]), mais recentes primeiro.
  Future<List<ConversationView>> _views(
    Session s,
    String me, {
    String? only,
  }) async {
    final rows = await s.execute(
      Sql.named('''
        select c.id::text, c.kind, c.title, c.last_message_at,
               lm.body, lm.sender_profile_id::text, lm.created_at,
               (select count(*)::int from messages m
                where m.conversation_id = c.id and m.deleted_at is null
                  and m.sender_profile_id <> @me
                  and m.created_at > coalesce(cm.last_read_at, cm.joined_at))
        from conversation_members cm
        join conversations c on c.id = cm.conversation_id
        left join lateral (
          select body, sender_profile_id, created_at from messages m
          where m.conversation_id = c.id and m.deleted_at is null
          order by m.created_at desc, m.id desc limit 1
        ) lm on true
        where cm.profile_id = @me and (@only::uuid is null or c.id = @only::uuid)
        order by c.last_message_at desc, c.id
      '''),
      parameters: {'me': me, 'only': only},
    );
    if (rows.isEmpty) return [];
    final memberRows = await s.execute(
      Sql.named(
        'select m.conversation_id::text, p.id::text, p.display_name from conversation_members m join app_profiles p on p.id = m.profile_id where m.conversation_id = any(@ids:_uuid) order by m.joined_at, p.id',
      ),
      parameters: {
        'ids': [for (final r in rows) r[0] as String],
      },
    );
    final members = <String, List<ChatMember>>{};
    for (final r in memberRows) {
      members
          .putIfAbsent(r[0] as String, () => [])
          .add(
            ChatMember(profileId: r[1] as String, displayName: r[2] as String),
          );
    }
    return [
      for (final r in rows)
        () {
          final all = members[r[0] as String] ?? const <ChatMember>[];
          final direct = r[1] == 'direct';
          final other = all.where((m) => m.profileId != me.toLowerCase());
          return ConversationView(
            id: r[0] as String,
            kind: r[1] as String,
            title: direct
                ? (other.isEmpty ? '' : other.first.displayName)
                : r[2] as String,
            members: all,
            lastMessage: r[4] == null
                ? null
                : {
                    'body': r[4],
                    'senderProfileId': r[5],
                    'createdAt': (r[6] as DateTime).toUtc().toIso8601String(),
                  },
            unreadCount: r[7] as int,
            lastMessageAt: r[3] as DateTime,
          );
        }(),
    ];
  }
}
