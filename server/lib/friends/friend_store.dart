import 'package:postgres/postgres.dart';

import '../ranking/ranking_calculator.dart';
import '../ranking/ranking_store.dart';

const maxFriendsPerProfile = 200;
const maxPendingRequestsPerProfile = 50;

enum FriendFailure {
  codeNotFound,
  selfRequest,
  alreadyFriends,
  requestPending,
  limitReached,
}

class FriendException implements Exception {
  const FriendException(this.failure);
  final FriendFailure failure;
}

/// Convite visto por um dos lados; só expõe nome e usuário do outro.
class FriendRequestView {
  const FriendRequestView({
    required this.id,
    required this.direction,
    required this.status,
    required this.displayName,
    required this.username,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String direction;
  final String status;
  final String displayName;
  final String username;
  final DateTime createdAt;
  final DateTime? respondedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'direction': direction,
    'status': status,
    'displayName': displayName,
    'username': username,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'respondedAt': respondedAt?.toUtc().toIso8601String(),
  };
}

/// Atividade pública de um amigo: nunca e-mail, saúde ou perfil físico.
class FriendSummary {
  const FriendSummary({
    required this.profileId,
    required this.displayName,
    required this.username,
    required this.workoutsLast30Days,
    required this.streakDays,
    required this.lastWorkoutAt,
    required this.ranking,
  });

  final String profileId;
  final String displayName;
  final String username;
  final int workoutsLast30Days;
  final int streakDays;
  final DateTime? lastWorkoutAt;

  /// Ranking oficial calculado pelo servidor (pontuação, estágio, conquistas).
  final RankingResult ranking;

  Map<String, Object?> toJson() => {
    'profileId': profileId,
    'displayName': displayName,
    'username': username,
    'workoutsLast30Days': workoutsLast30Days,
    'streakDays': streakDays,
    'lastWorkoutAt': lastWorkoutAt?.toUtc().toIso8601String(),
    'totalScore': ranking.totalScore,
    'stage': ranking.stage.toJson(),
    'achievementsUnlocked': ranking.achievementsUnlocked,
  };
}

/// Amizades e convites, sempre relativos ao perfil da sessão.
class FriendStore {
  FriendStore(this._db) : _ranking = RankingStore(_db);
  final Connection _db;
  final RankingStore _ranking;

  /// Verdadeiro se os dois perfis têm amizade.
  Future<bool> areFriends(String x, String y) async {
    final (a, b) = _pair(x, y);
    final rows = await _db.execute(
      Sql.named(
        'select 1 from friendships where profile_a = @a and profile_b = @b',
      ),
      parameters: {'a': a, 'b': b},
    );
    return rows.isNotEmpty;
  }

  Future<String?> friendCode(String profileId) async {
    final rows = await _db.execute(
      Sql.named('select friend_code from app_profiles where id = @p'),
      parameters: {'p': profileId},
    );
    return rows.isEmpty ? null : rows.first[0] as String;
  }

  static const _viewColumns =
      'r.id::text, r.status, r.created_at, r.responded_at, p.display_name, coalesce(u.username, \'\')';
  static const _viewJoin =
      'join app_profiles p on p.id = @other left join users u on u.profile_id = p.id';

  FriendRequestView _view(List<Object?> r, String direction) =>
      FriendRequestView(
        id: r[0] as String,
        direction: direction,
        status: r[1] as String,
        createdAt: r[2] as DateTime,
        respondedAt: r[3] as DateTime?,
        displayName: r[4] as String,
        username: r[5] as String,
      );

  /// Lança [FriendException] para código inexistente, auto-convite, já amigos,
  /// convite pendente (qualquer direção) ou limites.
  Future<FriendRequestView> send(String profileId, String code) => _db.runTx((
    tx,
  ) async {
    final target = await tx.execute(
      Sql.named('select id::text from app_profiles where friend_code = @c'),
      parameters: {'c': code},
    );
    if (target.isEmpty) {
      throw const FriendException(FriendFailure.codeNotFound);
    }
    final other = target.first[0] as String;
    if (other == profileId) {
      throw const FriendException(FriendFailure.selfRequest);
    }
    final (a, b) = _pair(profileId, other);
    // Serializa convites do mesmo par.
    await tx.execute(
      Sql.named('select pg_advisory_xact_lock(hashtext(@k))'),
      parameters: {'k': 'friends:$a:$b'},
    );
    final friends = await tx.execute(
      Sql.named(
        'select 1 from friendships where profile_a = @a and profile_b = @b',
      ),
      parameters: {'a': a, 'b': b},
    );
    if (friends.isNotEmpty) {
      throw const FriendException(FriendFailure.alreadyFriends);
    }
    final pending = await tx.execute(
      Sql.named(
        "select 1 from friend_requests where status = 'pending' and least(from_profile_id, to_profile_id) = @a and greatest(from_profile_id, to_profile_id) = @b",
      ),
      parameters: {'a': a, 'b': b},
    );
    if (pending.isNotEmpty) {
      throw const FriendException(FriendFailure.requestPending);
    }
    if (await _friendCount(tx, profileId) >= maxFriendsPerProfile ||
        await _pendingCount(tx, profileId) >= maxPendingRequestsPerProfile ||
        await _pendingCount(tx, other) >= maxPendingRequestsPerProfile) {
      throw const FriendException(FriendFailure.limitReached);
    }
    final inserted = await tx.execute(
      Sql.named(
        'insert into friend_requests (from_profile_id, to_profile_id) values (@f, @t) returning id::text',
      ),
      parameters: {'f': profileId, 't': other},
    );
    final rows = await tx.execute(
      Sql.named(
        'select $_viewColumns from friend_requests r $_viewJoin where r.id = @id',
      ),
      parameters: {'id': inserted.first[0], 'other': other},
    );
    return _view(rows.first, 'sent');
  });

  Future<List<FriendRequestView>> pending(String profileId) async {
    final rows = await _db.execute(
      Sql.named(
        "select r.id::text, r.status, r.created_at, r.responded_at, p.display_name, coalesce(u.username, ''), r.from_profile_id = @me as sent "
        'from friend_requests r '
        'join app_profiles p on p.id = case when r.from_profile_id = @me then r.to_profile_id else r.from_profile_id end '
        'left join users u on u.profile_id = p.id '
        "where r.status = 'pending' and (r.from_profile_id = @me or r.to_profile_id = @me) "
        'order by r.created_at desc, r.id',
      ),
      parameters: {'me': profileId},
    );
    return [for (final r in rows) _view(r, r[6] == true ? 'sent' : 'received')];
  }

  /// Responde como destinatário. Nulo se não existe, já foi respondido ou
  /// pertence a outra pessoa. Aceitar cria a amizade na mesma transação.
  Future<FriendRequestView?> respond(
    String profileId,
    String requestId, {
    required bool accept,
  }) => _db.runTx((tx) async {
    final found = await tx.execute(
      Sql.named(
        "select from_profile_id::text from friend_requests where id = @id and to_profile_id = @me and status = 'pending' for update",
      ),
      parameters: {'id': requestId, 'me': profileId},
    );
    if (found.isEmpty) return null;
    final sender = found.first[0] as String;
    if (accept) {
      if (await _friendCount(tx, profileId) >= maxFriendsPerProfile ||
          await _friendCount(tx, sender) >= maxFriendsPerProfile) {
        throw const FriendException(FriendFailure.limitReached);
      }
      final (a, b) = _pair(profileId, sender);
      await tx.execute(
        Sql.named(
          'insert into friendships (profile_a, profile_b) values (@a, @b) on conflict do nothing',
        ),
        parameters: {'a': a, 'b': b},
      );
    }
    await tx.execute(
      Sql.named(
        'update friend_requests set status = @s, responded_at = now() where id = @id',
      ),
      parameters: {'s': accept ? 'accepted' : 'declined', 'id': requestId},
    );
    final rows = await tx.execute(
      Sql.named(
        'select $_viewColumns from friend_requests r $_viewJoin where r.id = @id',
      ),
      parameters: {'id': requestId, 'other': sender},
    );
    return _view(rows.first, 'received');
  });

  /// Amigos e o próprio perfil com atividade calculada por SQL.
  Future<(FriendSummary, List<FriendSummary>)> friends(String profileId) async {
    final ids = [
      profileId,
      ...[
        for (final r in await _db.execute(
          Sql.named(
            'select case when profile_a = @me then profile_b else profile_a end::text from friendships where profile_a = @me or profile_b = @me',
          ),
          parameters: {'me': profileId},
        ))
          r[0] as String,
      ],
    ];
    final rows = await _db.execute(
      Sql.named('''
        with ids as (select unnest(@ids:_uuid) as id),
        sessions as (
          select s.profile_id, s.performed_at,
                 (s.performed_at at time zone 'America/Sao_Paulo')::date as day
          from workout_sessions s
          where s.deleted_at is null and s.profile_id in (select id from ids)
            and s.performed_at <= now()
        ),
        days as (select distinct profile_id, day from sessions),
        islands as (
          select profile_id, count(*)::int as len, max(day) as last_day
          from (
            select profile_id, day,
                   day - (row_number() over (partition by profile_id order by day))::int as grp
            from days
          ) g
          group by profile_id, grp
        ),
        streaks as (
          select profile_id, len from islands
          where last_day >= (now() at time zone 'America/Sao_Paulo')::date - 1
        ),
        stats as (
          select profile_id,
                 count(*) filter (where performed_at >= now() - interval '30 days')::int as recent,
                 max(performed_at) as last_at
          from sessions group by profile_id
        )
        select p.id::text, p.display_name, coalesce(u.username, ''),
               coalesce(st.recent, 0), coalesce(sk.len, 0), st.last_at
        from ids
        join app_profiles p on p.id = ids.id
        left join users u on u.profile_id = p.id
        left join stats st on st.profile_id = p.id
        left join streaks sk on sk.profile_id = p.id
        order by p.display_name, p.id
      '''),
      parameters: {'ids': ids},
    );
    final rankings = await _ranking.rankings(ids);
    final all = [
      for (final r in rows)
        FriendSummary(
          profileId: r[0] as String,
          displayName: r[1] as String,
          username: r[2] as String,
          workoutsLast30Days: (r[3] as num).toInt(),
          streakDays: (r[4] as num).toInt(),
          lastWorkoutAt: r[5] as DateTime?,
          ranking: rankings[r[0] as String]!,
        ),
    ];
    return (
      all.firstWhere((f) => f.profileId == profileId),
      all.where((f) => f.profileId != profileId).toList(),
    );
  }

  /// Remove a amizade; falso se não existia.
  Future<bool> remove(String profileId, String friendId) async {
    final (a, b) = _pair(profileId, friendId);
    final rows = await _db.execute(
      Sql.named(
        'delete from friendships where profile_a = @a and profile_b = @b returning 1',
      ),
      parameters: {'a': a, 'b': b},
    );
    return rows.isNotEmpty;
  }

  Future<int> _friendCount(TxSession tx, String id) async =>
      (await tx.execute(
            Sql.named(
              'select count(*)::int from friendships where profile_a = @p or profile_b = @p',
            ),
            parameters: {'p': id},
          )).first[0]
          as int;

  Future<int> _pendingCount(TxSession tx, String id) async =>
      (await tx.execute(
            Sql.named(
              "select count(*)::int from friend_requests where status = 'pending' and (from_profile_id = @p or to_profile_id = @p)",
            ),
            parameters: {'p': id},
          )).first[0]
          as int;
}

/// Par ordenado como o Postgres ordena uuid (texto minúsculo em hexadecimal).
(String, String) _pair(String x, String y) {
  final a = x.toLowerCase(), b = y.toLowerCase();
  return a.compareTo(b) < 0 ? (a, b) : (b, a);
}
