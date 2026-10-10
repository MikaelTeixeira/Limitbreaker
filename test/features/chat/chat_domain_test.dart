import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/chat/domain/chat_domain.dart';

ChatMessageView msg(String id, DateTime at) => ChatMessageView(
  id: id,
  senderProfileId: 'p',
  senderName: 'N',
  body: id,
  createdAt: at,
);

void main() {
  group('chatErrorMessage', () {
    test('cada código conhecido tem mensagem própria e sem texto cru', () {
      const codes = [
        'validation_failed',
        'forbidden',
        'conversation_not_found',
        'message_not_found',
        'not_friends',
        'direct_conversation',
        'member_limit_reached',
        'rate_limited',
        'unauthorized',
      ];
      final messages = {for (final c in codes) c: chatErrorMessage(c)};
      expect(messages.values.toSet().length, codes.length);
      for (final e in messages.entries) {
        expect(e.value, isNot(contains('_')), reason: e.key);
        expect(e.value, isNot(contains(e.key)));
      }
    });

    test('nulo e desconhecido usam a mensagem genérica', () {
      expect(chatErrorMessage(null), chatErrorMessage('xyz'));
      expect(chatErrorMessage(null), contains('Tente novamente'));
    });
  });

  group('groupMessagesByDay', () {
    test('lista vazia gera nenhum grupo', () {
      expect(groupMessagesByDay([]), isEmpty);
    });

    test('agrupa por dia local, em ordem cronológica, qualquer entrada', () {
      final a = msg('a', DateTime(2026, 10, 9, 23, 59));
      final b = msg('b', DateTime(2026, 10, 10, 0, 0));
      final c = msg('c', DateTime(2026, 10, 10, 18, 30));
      final d = msg('d', DateTime(2026, 10, 12, 8));
      final groups = groupMessagesByDay([d, b, a, c]);
      expect(groups.map((g) => g.day), [
        DateTime(2026, 10, 9),
        DateTime(2026, 10, 10),
        DateTime(2026, 10, 12),
      ]);
      expect(groups[1].messages.map((m) => m.id), ['b', 'c']);
    });

    test('não muta a lista recebida', () {
      final list = [
        msg('b', DateTime(2026, 10, 10)),
        msg('a', DateTime(2026, 10, 9)),
      ];
      groupMessagesByDay(list);
      expect(list.map((m) => m.id), ['b', 'a']);
    });

    test('virada de mês e ano separa os dias', () {
      final groups = groupMessagesByDay([
        msg('x', DateTime(2025, 12, 31, 23, 59)),
        msg('y', DateTime(2026, 1, 1, 0, 1)),
      ]);
      expect(groups.length, 2);
    });
  });

  group('dayLabel', () {
    final now = DateTime(2026, 10, 10, 15);
    test('Hoje, Ontem e data completa', () {
      expect(dayLabel(DateTime(2026, 10, 10), now: now), 'Hoje');
      expect(dayLabel(DateTime(2026, 10, 9), now: now), 'Ontem');
      expect(dayLabel(DateTime(2026, 10, 8), now: now), '08/10/2026');
      expect(dayLabel(DateTime(2025, 1, 5), now: now), '05/01/2025');
    });

    test('Ontem atravessa a virada de mês', () {
      expect(
        dayLabel(DateTime(2026, 9, 30), now: DateTime(2026, 10, 1)),
        'Ontem',
      );
    });

    test('dia futuro mostra a data', () {
      expect(dayLabel(DateTime(2026, 10, 11), now: now), '11/10/2026');
    });
  });

  group('normalizeMessageBody', () {
    test('faz trim e aceita de 1 a 2000 caracteres', () {
      expect(normalizeMessageBody('  oi  '), 'oi');
      expect(normalizeMessageBody('x'), 'x');
      expect(normalizeMessageBody('x' * 2000), 'x' * 2000);
    });

    test('rejeita vazio, só espaços e 2001 caracteres', () {
      expect(normalizeMessageBody(''), isNull);
      expect(normalizeMessageBody('   \n\t '), isNull);
      expect(normalizeMessageBody('x' * 2001), isNull);
    });

    test('o limite vale depois do trim', () {
      expect(normalizeMessageBody('  ${'x' * 2000}  '), 'x' * 2000);
    });

    test('texto é preservado sem interpretação', () {
      const html = '<b>oi</b> & *md*';
      expect(normalizeMessageBody(html), html);
    });
  });

  group('normalizeGroupTitle e seleção', () {
    test('título de 2 a 60 após trim', () {
      expect(normalizeGroupTitle(' Time '), 'Time');
      expect(normalizeGroupTitle('ab'), 'ab');
      expect(normalizeGroupTitle('x' * 60), 'x' * 60);
      expect(normalizeGroupTitle('a'), isNull);
      expect(normalizeGroupTitle('  a  '), isNull);
      expect(normalizeGroupTitle(''), isNull);
      expect(normalizeGroupTitle('x' * 61), isNull);
    });

    test('seleção válida de 1 a 19 amigos', () {
      expect(isValidGroupSelection(0), isFalse);
      expect(isValidGroupSelection(1), isTrue);
      expect(isValidGroupSelection(19), isTrue);
      expect(isValidGroupSelection(20), isFalse);
      expect(isValidGroupSelection(-1), isFalse);
    });
  });

  group('fromJson', () {
    test('ChatMessageView com campos faltando ou nulos', () {
      final m = ChatMessageView.fromJson({'id': 'm1'});
      expect(m.id, 'm1');
      expect(m.senderName, '');
      expect(m.body, '');
      expect(m.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
      final nulls = ChatMessageView.fromJson({
        'id': 'm2',
        'senderName': null,
        'body': null,
        'createdAt': null,
      });
      expect(nulls.body, '');
      expect(nulls.senderName, '');
    });

    test('ChatMessageView normaliza id do remetente e data', () {
      final m = ChatMessageView.fromJson({
        'id': 'm',
        'senderProfileId': 'ABC-DEF',
        'senderName': 'Ana',
        'body': 'oi',
        'createdAt': '2026-10-10T12:00:00Z',
      });
      expect(m.senderProfileId, 'abc-def');
      expect(m.createdAt.toUtc(), DateTime.utc(2026, 10, 10, 12));
    });

    test('ChatMessageView com data inválida usa epoch', () {
      expect(
        ChatMessageView.fromJson({'id': 'x', 'createdAt': 'lixo'}).createdAt,
        DateTime.fromMillisecondsSinceEpoch(0),
      );
    });

    test('ChatMemberView', () {
      final m = ChatMemberView.fromJson({'profileId': 'ABC'});
      expect(m.profileId, 'abc');
      expect(m.displayName, '');
    });

    test('ChatConversationView completa', () {
      final c = ChatConversationView.fromJson({
        'id': 'c1',
        'kind': 'group',
        'title': 'Time',
        'members': [
          {'profileId': 'A', 'displayName': 'Ana'},
          {'profileId': 'B', 'displayName': 'Bia'},
        ],
        'unreadCount': 3,
        'lastMessageAt': '2026-10-10T12:00:00Z',
        'lastMessage': {'body': 'oi', 'senderProfileId': 'A'},
      });
      expect(c.isGroup, isTrue);
      expect(c.members.map((m) => m.profileId), ['a', 'b']);
      expect(c.unreadCount, 3);
      expect(c.lastMessageBody, 'oi');
      expect(c.lastMessageSenderId, 'a');
    });

    test('ChatConversationView mínima, sem última mensagem', () {
      final c = ChatConversationView.fromJson({'id': 'c2', 'kind': 'direct'});
      expect(c.isGroup, isFalse);
      expect(c.title, '');
      expect(c.members, isEmpty);
      expect(c.unreadCount, 0);
      expect(c.lastMessageBody, isNull);
      expect(c.lastMessageSenderId, isNull);
      expect(c.lastMessageAt, DateTime.fromMillisecondsSinceEpoch(0));
    });

    test('lastMessage nulo ou fora do formato não quebra', () {
      expect(
        ChatConversationView.fromJson({
          'id': 'c',
          'lastMessage': null,
        }).lastMessageBody,
        isNull,
      );
      expect(
        ChatConversationView.fromJson({
          'id': 'c',
          'lastMessage': 'texto',
        }).lastMessageBody,
        isNull,
      );
    });
  });
}
