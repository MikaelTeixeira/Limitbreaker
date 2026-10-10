import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/friends/domain/friends_domain.dart';

FriendEntry entry(
  String id, {
  int workouts = 0,
  int streak = 0,
  String name = 'Nome',
}) => FriendEntry(
  profileId: id,
  displayName: name,
  username: 'u$id',
  workoutsLast30Days: workouts,
  streakDays: streak,
);

void main() {
  group('normalizeFriendCode', () {
    test('aceita o formato LB- + 8 caracteres válidos', () {
      expect(normalizeFriendCode('LB-ABCDEFGH'), 'LB-ABCDEFGH');
      expect(normalizeFriendCode('LB-23456789'), 'LB-23456789');
    });

    test('normaliza minúsculas e espaços nas pontas', () {
      expect(normalizeFriendCode('  lb-abcdefgh \n'), 'LB-ABCDEFGH');
      expect(normalizeFriendCode('\tLb-aBcDeFgH'), 'LB-ABCDEFGH');
    });

    test('rejeita caracteres ambíguos 0, O, 1, I e L no corpo', () {
      for (final bad in ['0', 'O', '1', 'I', 'L']) {
        expect(
          normalizeFriendCode('LB-ABCDEF${bad}H'),
          isNull,
          reason: 'contém $bad',
        );
      }
    });

    test('rejeita tamanho errado, prefixo errado e espaços internos', () {
      for (final bad in [
        '',
        '   ',
        'LB-',
        'LB-ABCDEFG',
        'LB-ABCDEFGHJ',
        'XX-ABCDEFGH',
        'ABCDEFGH',
        'LBABCDEFGH',
        'LB ABCDEFGH',
        'LB-ABCD EFG',
        'LB-ABCDEFG-',
        'LB-ÁBCDEFGH',
        'LB-ABCDEFGH\nLB-ABCDEFGH',
      ]) {
        expect(normalizeFriendCode(bad), isNull, reason: '"$bad"');
      }
    });
  });

  group('rankFriends', () {
    test('ordena por treinos em 30 dias decrescente', () {
      final r = rankFriends(entry('me', workouts: 5), [
        entry('a', workouts: 9),
        entry('b', workouts: 1),
      ]);
      expect(r.map((e) => e.entry.profileId), ['a', 'me', 'b']);
      expect(r.map((e) => e.position), [1, 2, 3]);
    });

    test('desempata por sequência decrescente', () {
      final r = rankFriends(entry('me', workouts: 4, streak: 1), [
        entry('a', workouts: 4, streak: 3),
        entry('b', workouts: 4, streak: 2),
      ]);
      expect(r.map((e) => e.entry.profileId), ['a', 'b', 'me']);
    });

    test('empate total mantém a ordem de entrada, usuário primeiro', () {
      final r = rankFriends(entry('me', workouts: 2, streak: 2), [
        entry('a', workouts: 2, streak: 2),
        entry('b', workouts: 2, streak: 2),
      ]);
      expect(r.map((e) => e.entry.profileId), ['me', 'a', 'b']);
      expect(r.map((e) => e.position), [1, 2, 3]);
    });

    test('só o usuário é destacado (isMe) e sempre está presente', () {
      final r = rankFriends(entry('me'), [entry('a', workouts: 3)]);
      expect(r.where((e) => e.isMe).length, 1);
      expect(r.singleWhere((e) => e.isMe).entry.profileId, 'me');
      expect(r.first.isMe, isFalse);
    });

    test('sem amigos devolve só o usuário na posição 1', () {
      final r = rankFriends(entry('me'), []);
      expect(r.length, 1);
      expect(r.single.position, 1);
      expect(r.single.isMe, isTrue);
    });

    test('não muta a lista de amigos recebida', () {
      final friends = [entry('a', workouts: 1), entry('b', workouts: 9)];
      rankFriends(entry('me'), friends);
      expect(friends.map((f) => f.profileId), ['a', 'b']);
    });
  });

  group('fromJson', () {
    test('FriendEntry lê campos e tolera ausentes/nulos', () {
      final e = FriendEntry.fromJson({
        'profileId': 'p1',
        'displayName': 'Ana',
        'username': 'ana',
        'workoutsLast30Days': 7,
        'streakDays': 3,
        'lastWorkoutAt': '2026-10-01T10:00:00Z',
      });
      expect(e.workoutsLast30Days, 7);
      expect(e.lastWorkoutAt, DateTime.utc(2026, 10, 1, 10));

      final empty = FriendEntry.fromJson({'profileId': 'p2'});
      expect(empty.displayName, '');
      expect(empty.workoutsLast30Days, 0);
      expect(empty.streakDays, 0);
      expect(empty.lastWorkoutAt, isNull);
    });

    test('FriendEntry com data inválida não quebra', () {
      expect(
        FriendEntry.fromJson({
          'profileId': 'p',
          'lastWorkoutAt': 'lixo',
        }).lastWorkoutAt,
        isNull,
      );
    });

    test('FriendInvite distingue recebido de enviado', () {
      expect(
        FriendInvite.fromJson({
          'id': 'i1',
          'direction': 'received',
          'displayName': 'Bia',
          'username': 'bia',
        }).received,
        isTrue,
      );
      expect(
        FriendInvite.fromJson({'id': 'i2', 'direction': 'sent'}).received,
        isFalse,
      );
    });
  });

  group('friendErrorMessage', () {
    test('cada código conhecido tem mensagem própria em português', () {
      const codes = [
        'validation_failed',
        'code_not_found',
        'self_request',
        'already_friends',
        'request_pending',
        'friend_limit_reached',
        'request_not_found',
        'friend_not_found',
        'unauthorized',
        'rate_limited',
      ];
      final messages = {for (final c in codes) c: friendErrorMessage(c)};
      expect(messages.values.toSet().length, codes.length);
      for (final entry in messages.entries) {
        expect(entry.value, isNot(contains(entry.key)));
        expect(entry.value, isNot(contains('_')));
      }
    });

    test('código desconhecido ou nulo usa mensagem genérica', () {
      expect(friendErrorMessage(null), friendErrorMessage('qualquer_coisa'));
      expect(friendErrorMessage(null), contains('Tente novamente'));
    });
  });
}
