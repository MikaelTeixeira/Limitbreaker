import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/chat/domain/chat_domain.dart';

import '../friends/friends_fake_api.dart';
import 'chat_fake_api.dart';
import 'chat_pump.dart';

FakeChatApi directApi() => FakeChatApi()
  ..conversations = [conversation('c1')]
  ..messages = {
    'c1': [
      message('m1', 1, body: 'Oi, tudo bem?'),
      message('m2', 2, sender: meId, name: 'Eu Mesmo', body: 'Tudo ótimo'),
    ],
  };

Finder field() => find.widgetWithText(TextField, 'Mensagem');

void main() {
  group('lista de conversas', () {
    testWidgets('vazio', (tester) async {
      await pumpChat(tester, FakeChatApi(), '/chats', (_) async {
        expect(find.textContaining('Nenhuma conversa ainda'), findsOneWidget);
      });
    });

    testWidgets('erro mostra mensagem e Tentar novamente recarrega', (
      tester,
    ) async {
      final api = FakeChatApi()..failConversations = true;
      await pumpChat(tester, api, '/chats', (_) async {
        expect(
          find.text('Não foi possível carregar as conversas.'),
          findsOneWidget,
        );
        api.failConversations = false;
        api.conversations = [conversation('c1')];
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Ana'), findsOneWidget);
      });
    });

    testWidgets('mostra prévia, "Você:" e selo de não lidas', (tester) async {
      final api = FakeChatApi()
        ..conversations = [
          conversation(
            'c1',
            unread: 3,
            last: {'body': 'Bora treinar?', 'senderProfileId': 'friend'},
          ),
          conversation(
            'c2',
            kind: 'group',
            title: 'Time',
            last: {'body': 'fechado', 'senderProfileId': meId},
          ),
          conversation('c3', title: 'Bia'),
        ];
      final handle = tester.ensureSemantics();
      await pumpChat(tester, api, '/chats', (_) async {
        expect(find.text('Bora treinar?'), findsOneWidget);
        expect(find.text('Você: fechado'), findsOneWidget);
        expect(find.text('Sem mensagens'), findsOneWidget);
        expect(find.byType(Badge), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('3 não lidas')), findsOneWidget);
        handle.dispose();
        expect(find.byIcon(Icons.groups_outlined), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      final api = FakeChatApi()
        ..conversations = [
          conversation(
            'c1',
            unread: 12,
            title: 'Conversa com um título extremamente longo para testar',
            last: {
              'body': 'Uma mensagem muito longa ' * 10,
              'senderProfileId': 'friend',
            },
          ),
        ];
      await pumpChat(tester, api, '/chats', (_) async {
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });

  group('tela de conversa', () {
    testWidgets('mostra mensagens, autor, dia e título', (tester) async {
      final api = directApi();
      await pumpChat(tester, api, '/chats/c1', (_) async {
        expect(find.text('Oi, tudo bem?'), findsOneWidget);
        expect(find.text('Tudo ótimo'), findsOneWidget);
        expect(find.text('Você'), findsWidgets);
        expect(find.text('Ana'), findsWidgets);
        expect(find.text(dayLabel(DateTime(2026, 10, 10))), findsOneWidget);
        expect(find.byTooltip('Detalhes do grupo'), findsNothing);
      });
    });

    testWidgets('estado sem mensagens', (tester) async {
      final api = FakeChatApi()..conversations = [conversation('c1')];
      await pumpChat(tester, api, '/chats/c1', (_) async {
        expect(find.text('Nenhuma mensagem ainda. Diga olá!'), findsOneWidget);
      });
    });

    testWidgets('erro de carga mostra Tentar novamente', (tester) async {
      final api = directApi()..failMessages = true;
      await pumpChat(tester, api, '/chats/c1', (_) async {
        expect(find.text('Tentar novamente'), findsOneWidget);
        api.failMessages = false;
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Oi, tudo bem?'), findsOneWidget);
      });
    });

    testWidgets('envia mensagem, limpa o campo e a exibe', (tester) async {
      final api = directApi();
      await pumpChat(tester, api, '/chats/c1', (_) async {
        await tester.enterText(field(), '  Vamos!  ');
        await tester.tap(find.byTooltip('Enviar mensagem'));
        await tester.pumpAndSettle();
        final post = api.requests.firstWhere(
          (r) => r.method == 'POST' && r.url.path.endsWith('/messages'),
        );
        expect(jsonDecode(post.body), {'body': 'Vamos!'});
        expect(find.text('Vamos!'), findsOneWidget);
        expect(tester.widget<TextField>(field()).controller!.text, isEmpty);
      });
    });

    testWidgets('mensagem vazia não é enviada', (tester) async {
      final api = directApi();
      await pumpChat(tester, api, '/chats/c1', (_) async {
        await tester.enterText(field(), '   ');
        await tester.tap(find.byTooltip('Enviar mensagem'));
        await tester.pumpAndSettle();
        expect(api.sendCalls, 0);
      });
    });

    testWidgets('429 mostra aviso em português e mantém o texto', (
      tester,
    ) async {
      final api = directApi()..sendError = (429, 'rate_limited');
      await pumpChat(tester, api, '/chats/c1', (_) async {
        await tester.enterText(field(), 'rápido demais');
        await tester.tap(find.byTooltip('Enviar mensagem'));
        await tester.pumpAndSettle();
        expect(
          find.text('Muitas mensagens. Aguarde um instante.'),
          findsOneWidget,
        );
        expect(find.textContaining('CRU'), findsNothing);
        expect(
          tester.widget<TextField>(field()).controller!.text,
          'rápido demais',
        );
      });
    });

    testWidgets('sem amizade (409 not_friends): leitura e sem campo', (
      tester,
    ) async {
      final api = directApi()..sendError = (409, 'not_friends');
      await pumpChat(tester, api, '/chats/c1', (_) async {
        await tester.enterText(field(), 'oi');
        await tester.tap(find.byTooltip('Enviar mensagem'));
        await tester.pumpAndSettle();
        expect(
          find.text('Você não é mais amigo desta pessoa.'),
          findsOneWidget,
        );
        expect(field(), findsNothing);
        expect(find.byTooltip('Enviar mensagem'), findsNothing);
        expect(find.text('Oi, tudo bem?'), findsOneWidget);
      });
    });

    testWidgets('apagar pede confirmação e remove só as minhas', (
      tester,
    ) async {
      final api = directApi();
      await pumpChat(tester, api, '/chats/c1', (_) async {
        // Só a mensagem do usuário tem botão de apagar.
        expect(find.byTooltip('Apagar mensagem'), findsOneWidget);
        await tester.tap(find.byTooltip('Apagar mensagem'));
        await tester.pumpAndSettle();
        expect(find.text('Apagar mensagem?'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(find.text('Tudo ótimo'), findsOneWidget);

        await tester.tap(find.byTooltip('Apagar mensagem'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Apagar'));
        await tester.pumpAndSettle();
        expect(find.text('Tudo ótimo'), findsNothing);
        expect(
          api.requests.where((r) => r.method == 'DELETE').single.url.path,
          '/messages/m2',
        );
      });
    });

    testWidgets('polling de 5 s traz mensagem nova', (tester) async {
      final api = directApi();
      await pumpChat(tester, api, '/chats/c1', (_) async {
        api.messages['c1'] = [
          ...api.messages['c1']!,
          message('m9', 9, body: 'Chegou agora'),
        ];
        expect(find.text('Chegou agora'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Chegou agora'), findsOneWidget);
      });
    });

    testWidgets('carregar anteriores acrescenta sem duplicar', (tester) async {
      final api = FakeChatApi()
        ..conversations = [conversation('c1')]
        ..messages = {
          'c1': [
            for (var i = 1; i <= 55; i++)
              message('m$i', i % 60, body: 'msg número $i')
                ..['createdAt'] = DateTime.utc(
                  2026,
                  10,
                  10,
                  12,
                  0,
                  i,
                ).toIso8601String(),
          ],
        };
      await pumpChat(tester, api, '/chats/c1', (_) async {
        await tester.scrollUntilVisible(
          find.text('Carregar anteriores'),
          500,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Carregar anteriores'));
        await tester.pumpAndSettle();
        expect(api.lastBeforeParam, isNotNull);
        expect(find.text('Carregar anteriores'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('grupo mostra o botão de detalhes', (tester) async {
      final api = FakeChatApi()
        ..conversations = [conversation('g1', kind: 'group', title: 'Time')];
      await pumpChat(tester, api, '/chats/g1', (_) async {
        expect(find.text('Time'), findsOneWidget);
        expect(find.byTooltip('Detalhes do grupo'), findsOneWidget);
      });
    });

    testWidgets('texto com HTML aparece literal', (tester) async {
      final api = FakeChatApi()
        ..conversations = [conversation('c1')]
        ..messages = {
          'c1': [message('m1', 1, body: '<script>alert(1)</script> **x**')],
        };
      await pumpChat(tester, api, '/chats/c1', (_) async {
        expect(find.text('<script>alert(1)</script> **x**'), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      final api = directApi();
      api.messages['c1'] = [
        message('m1', 1, body: 'Mensagem bem longa ' * 20),
        message(
          'm2',
          2,
          sender: meId,
          name: 'Eu Mesmo',
          body: 'resposta ' * 30,
        ),
      ];
      await pumpChat(tester, api, '/chats/c1', (_) async {
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });

  group('selo de não lidas em Amigos', () {
    testWidgets('soma as não lidas de todas as conversas', (tester) async {
      final handle = tester.ensureSemantics();
      final api = FakeChatApi()
        ..conversations = [
          conversation('c1', unread: 2),
          conversation('c2', unread: 3, title: 'Bia'),
        ];
      await pumpChat(tester, api, '/friends', (_) async {
        final badge = tester.widget<Badge>(find.byType(Badge).first);
        expect(badge.isLabelVisible, isTrue);
        expect((badge.label as Text).data, '5');
        expect(
          find.bySemanticsLabel(RegExp('Conversas, 5 não lidas')),
          findsOneWidget,
        );
        handle.dispose();
      });
    });

    testWidgets('sem não lidas o selo fica oculto', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpChat(tester, FakeChatApi(), '/friends', (_) async {
        final badge = tester.widget<Badge>(find.byType(Badge).first);
        expect(badge.isLabelVisible, isFalse);
        expect(find.bySemanticsLabel(RegExp('^Conversas\$')), findsOneWidget);
        handle.dispose();
      });
    });

    testWidgets('tocar no amigo abre/cria a conversa direta', (tester) async {
      final api = FakeChatApi()
        ..friends = [person('friend', 'Ana', workouts: 3)];
      await pumpChat(tester, api, '/friends', (_) async {
        await tester.tap(find.text('Ana'));
        await tester.pumpAndSettle();
        expect(find.text('ABRIR CHAT'), findsOneWidget);
        await tester.tap(find.text('ABRIR CHAT'));
        await tester.pumpAndSettle();
        final post = api.requests.firstWhere(
          (r) => r.method == 'POST' && r.url.path == '/conversations',
        );
        expect(jsonDecode(post.body), {
          'kind': 'direct',
          'friendProfileId': 'friend',
        });
      });
    });

    testWidgets('erro ao abrir conversa mostra mensagem em português', (
      tester,
    ) async {
      final api = FakeChatApi()
        ..friends = [person('friend', 'Ana', workouts: 3)]
        ..createError = (409, 'not_friends');
      await pumpChat(tester, api, '/friends', (_) async {
        await tester.tap(find.text('Ana'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ABRIR CHAT'));
        await tester.pumpAndSettle();
        expect(
          find.text('Só é possível conversar com amigos.'),
          findsOneWidget,
        );
        expect(find.textContaining('CRU'), findsNothing);
      });
    });
  });
}
