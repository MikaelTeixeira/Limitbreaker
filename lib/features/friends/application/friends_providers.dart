import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../domain/friends_domain.dart';

/// Amigos e o próprio usuário, ordenados no ranking provisório de 30 dias.
class FriendsData {
  const FriendsData({required this.me, required this.friends});
  final FriendEntry me;
  final List<FriendEntry> friends;
  List<RankedFriend> get ranking => rankFriends(me, friends);

  /// Ranking oficial por pontuação total (desempate: sequência).
  List<RankedFriend> get officialRanking => rankFriendsOfficial(me, friends);
}

final friendsDataProvider = FutureProvider.autoDispose<FriendsData>((
  ref,
) async {
  final body = await LocalApi.instance.listFriends();
  return FriendsData(
    me: FriendEntry.fromJson(Map<String, dynamic>.from(body['me'] as Map)),
    friends: [
      for (final item in (body['items'] as List))
        FriendEntry.fromJson(Map<String, dynamic>.from(item as Map)),
    ],
  );
});

final friendCodeProvider = FutureProvider.autoDispose<String>(
  (ref) => LocalApi.instance.friendCode(),
);

/// Convites pendentes (recebidos e enviados).
final friendInvitesProvider = FutureProvider.autoDispose<List<FriendInvite>>(
  (ref) async => [
    for (final item in await LocalApi.instance.listFriendRequests())
      FriendInvite.fromJson(item),
  ],
);

/// Atualiza convites ao abrir e a cada 30 s enquanto houver ouvinte. Uma
/// falha de rede não derruba o selo: a última lista é mantida e a próxima
/// rodada tenta de novo.
final pendingInvitesPollingProvider =
    StreamProvider.autoDispose<List<FriendInvite>>((ref) async* {
      while (true) {
        try {
          yield [
            for (final item in await LocalApi.instance.listFriendRequests())
              FriendInvite.fromJson(item),
          ];
        } on Exception {
          // Mantém o último valor emitido; o selo é informativo.
        }
        await Future<void>.delayed(const Duration(seconds: 30));
      }
    });

/// Quantidade de convites recebidos pendentes (selo do sino).
final receivedInvitesCountProvider = Provider.autoDispose<int>(
  (ref) =>
      ref
          .watch(pendingInvitesPollingProvider)
          .value
          ?.where((i) => i.received)
          .length ??
      0,
);

/// Ações sobre amigos; devolve `null` em sucesso ou a mensagem de erro.
class FriendsActions {
  const FriendsActions(this._ref);
  final Ref _ref;

  void _refresh() {
    _ref.invalidate(friendsDataProvider);
    _ref.invalidate(friendInvitesProvider);
    _ref.invalidate(pendingInvitesPollingProvider);
  }

  Future<String?> _run(Future<void> Function() action) async {
    try {
      await action();
      _refresh();
      return null;
    } on LocalApiException catch (error) {
      // 404 indica lista desatualizada: recarrega para refletir o servidor.
      if (error.code == 'request_not_found' ||
          error.code == 'friend_not_found') {
        _refresh();
      }
      return friendErrorMessage(error.code);
    } catch (_) {
      return friendErrorMessage(null);
    }
  }

  Future<String?> sendRequest(String code) {
    final normalized = normalizeFriendCode(code);
    if (normalized == null) {
      return Future.value(friendErrorMessage('validation_failed'));
    }
    return _run(() => LocalApi.instance.sendFriendRequest(normalized));
  }

  Future<String?> accept(String id) =>
      _run(() => LocalApi.instance.acceptFriendRequest(id));

  Future<String?> decline(String id) =>
      _run(() => LocalApi.instance.declineFriendRequest(id));

  Future<String?> remove(String profileId) =>
      _run(() => LocalApi.instance.removeFriend(profileId));
}

final friendsActionsProvider = Provider<FriendsActions>(FriendsActions.new);
