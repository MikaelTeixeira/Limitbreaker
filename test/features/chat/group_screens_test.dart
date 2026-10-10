import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../friends/friends_fake_api.dart';
import 'chat_fake_api.dart';
import 'chat_pump.dart';

FakeChatApi apiWithFriends([int n = 3]) => FakeChatApi()
  ..friends = [
    for (var i = 1; i <= n; i++) person('f$i', 'Amigo $i', workouts: i),
  ];

Finder title() => find.widgetWithText(TextField, 'Título do grupo');

FakeChatApi groupApi() => FakeChatApi()
  ..friends = [
    person('f1', 'Amigo 1'),
    person('f2', 'Amigo 2'),
    person('f3', 'Amigo 3'),
  ]
  ..conversations = [
    conversation(
      'g1',
      kind: 'group',
      title: 'Time',
      members: [
        {'profileId': meId, 'displayName': 'Eu Mesmo'},
        {'profileId': 'f1', 'displayName': 'Amigo 1'},
        {'profileId': 'f2', 'displayName': 'Amigo 2'},
      ],
    ),
  ];

void main() {
  group('criar grupo', () {
    testWidgets('título inválido mostra erro e não envia', (tester) async {
      final api = apiWithFriends();
      await pumpChat(tester, api, '/chats/new-group', (_) async {
        await tester.enterText(title(), 'a');
        await tester.tap(find.byType(CheckboxListTile).first);
        await tester.pump();
        await tester.tap(find.text('CRIAR GRUPO'));
        await tester.pumpAndSettle();
        expect(
          find.text('O título deve ter de 2 a 60 caracteres.'),
          findsOneWidget,
        );
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      });
    });

    testWidgets('sem amigos selecionados mostra erro e não envia', (
      tester,
    ) async {
      final api = apiWithFriends();
      await pumpChat(tester, api, '/chats/new-group', (_) async {
        await tester.enterText(title(), 'Time');
        await tester.tap(find.text('CRIAR GRUPO'));
        await tester.pumpAndSettle();
        expect(find.text('Selecione de 1 a 19 amigos.'), findsOneWidget);
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      });
    });

    testWidgets('seleção atualiza o contador e pode ser desmarcada', (
      tester,
    ) async {
      await pumpChat(tester, apiWithFriends(), '/chats/new-group', (_) async {
        expect(find.text('Amigos (0/19)'), findsOneWidget);
        await tester.tap(find.text('Amigo 1'));
        await tester.tap(find.text('Amigo 2'));
        await tester.pump();
        expect(find.text('Amigos (2/19)'), findsOneWidget);
        await tester.tap(find.text('Amigo 1'));
        await tester.pump();
        expect(find.text('Amigos (1/19)'), findsOneWidget);
      });
    });

    testWidgets('limite de 19 amigos selecionáveis', (tester) async {
      await pumpChat(tester, apiWithFriends(21), '/chats/new-group', (_) async {
        for (var i = 1; i <= 21; i++) {
          final item = find.text('Amigo $i');
          await tester.ensureVisible(item);
          await tester.tap(item);
          await tester.pump();
        }
        expect(find.text('Amigos (19/19)'), findsOneWidget);
      });
    });

    testWidgets('cria o grupo, envia o contrato e abre a conversa', (
      tester,
    ) async {
      final api = apiWithFriends();
      await pumpChat(tester, api, '/chats/new-group', (_) async {
        await tester.enterText(title(), '  Treino da turma  ');
        await tester.tap(find.text('Amigo 1'));
        await tester.tap(find.text('Amigo 3'));
        await tester.pump();
        await tester.tap(find.text('CRIAR GRUPO'));
        await tester.pumpAndSettle();
        final post = api.requests.firstWhere(
          (r) => r.method == 'POST' && r.url.path == '/conversations',
        );
        final body = jsonDecode(post.body) as Map<String, dynamic>;
        expect(body['kind'], 'group');
        expect(body['title'], 'Treino da turma');
        expect(body['memberProfileIds'], unorderedEquals(['f1', 'f3']));
        // Abriu a conversa criada (tela de conversa com campo de mensagem).
        expect(find.widgetWithText(TextField, 'Mensagem'), findsOneWidget);
      });
    });

    testWidgets('erro do servidor aparece em português, sem texto cru', (
      tester,
    ) async {
      final api = apiWithFriends()..createError = (422, 'validation_failed');
      await pumpChat(tester, api, '/chats/new-group', (_) async {
        await tester.enterText(title(), 'Time');
        await tester.tap(find.text('Amigo 1'));
        await tester.pump();
        await tester.tap(find.text('CRIAR GRUPO'));
        await tester.pumpAndSettle();
        expect(
          find.text('Confira os dados informados e tente de novo.'),
          findsOneWidget,
        );
        expect(find.textContaining('CRU'), findsNothing);
        expect(
          find.text('CRIAR GRUPO'),
          findsOneWidget,
          reason: 'segue aberta',
        );
      });
    });

    testWidgets('sem amigos orienta a adicionar', (tester) async {
      await pumpChat(tester, FakeChatApi(), '/chats/new-group', (_) async {
        expect(
          find.text('Adicione amigos para criar um grupo.'),
          findsOneWidget,
        );
      });
    });

    testWidgets('erro ao carregar amigos oferece Tentar novamente', (
      tester,
    ) async {
      final api = apiWithFriends()..failFriends = true;
      await pumpChat(tester, api, '/chats/new-group', (_) async {
        expect(
          find.text('Não foi possível carregar seus amigos.'),
          findsOneWidget,
        );
        api.failFriends = false;
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Amigo 1'), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      await pumpChat(tester, apiWithFriends(), '/chats/new-group', (_) async {
        await tester.enterText(title(), 'Um título de grupo bem comprido ' * 2);
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });

  group('detalhes do grupo', () {
    testWidgets('lista membros, marca o usuário e não permite se remover', (
      tester,
    ) async {
      await pumpChat(tester, groupApi(), '/chats/g1/details', (_) async {
        expect(find.text('Time'), findsOneWidget);
        expect(find.text('3/20 membros'), findsOneWidget);
        expect(find.text('Eu Mesmo (você)'), findsOneWidget);
        expect(find.byTooltip('Remover Amigo 1'), findsOneWidget);
        expect(find.byTooltip('Remover Eu Mesmo'), findsNothing);
        expect(find.text('Adicionar membros'), findsOneWidget);
        expect(find.text('Sair do grupo'), findsOneWidget);
      });
    });

    testWidgets('admin remove membro após confirmar', (tester) async {
      final api = groupApi();
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.byTooltip('Remover Amigo 1'));
        await tester.pumpAndSettle();
        expect(find.text('Remover membro?'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);

        await tester.tap(find.byTooltip('Remover Amigo 1'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Remover'));
        await tester.pumpAndSettle();
        expect(
          api.requests.firstWhere((r) => r.method == 'DELETE').url.path,
          '/conversations/g1/members/f1',
        );
        expect(find.text('Amigo 1 foi removido.'), findsOneWidget);
        expect(find.byTooltip('Remover Amigo 1'), findsNothing);
      });
    });

    testWidgets('membro sem permissão recebe 403 em português', (tester) async {
      final api = groupApi()..memberError = (403, 'forbidden');
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.byTooltip('Remover Amigo 1'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Remover'));
        await tester.pumpAndSettle();
        expect(
          find.text('Apenas administradores do grupo podem fazer isso.'),
          findsOneWidget,
        );
        expect(find.textContaining('CRU'), findsNothing);
        expect(find.byTooltip('Remover Amigo 1'), findsOneWidget);
      });
    });

    testWidgets('admin adiciona só amigos que ainda não estão no grupo', (
      tester,
    ) async {
      final api = groupApi();
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.text('Adicionar membros'));
        await tester.pumpAndSettle();
        expect(find.text('Amigo 3'), findsOneWidget);
        expect(
          find.text('Amigo 1'),
          findsNWidgets(1),
          reason: 'só na lista do grupo',
        );
        final add = find.widgetWithText(FilledButton, 'ADICIONAR');
        expect(tester.widget<FilledButton>(add).onPressed, isNull);
        await tester.tap(find.text('Amigo 3'));
        await tester.pump();
        await tester.tap(add);
        await tester.pumpAndSettle();
        final post = api.requests.firstWhere(
          (r) => r.method == 'POST' && r.url.path.endsWith('/members'),
        );
        expect(jsonDecode(post.body), {
          'profileIds': ['f3'],
        });
        expect(find.text('Membros adicionados.'), findsOneWidget);
        expect(find.text('4/20 membros'), findsOneWidget);
      });
    });

    testWidgets('membro sem permissão não consegue adicionar (403)', (
      tester,
    ) async {
      final api = groupApi()..memberError = (403, 'forbidden');
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.text('Adicionar membros'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Amigo 3'));
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'ADICIONAR'));
        await tester.pumpAndSettle();
        expect(
          find.text('Apenas administradores do grupo podem fazer isso.'),
          findsOneWidget,
        );
        expect(find.text('3/20 membros'), findsOneWidget);
      });
    });

    testWidgets('limite de 20 membros mostra mensagem em português', (
      tester,
    ) async {
      final api = groupApi()..memberError = (409, 'member_limit_reached');
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.text('Adicionar membros'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Amigo 3'));
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'ADICIONAR'));
        await tester.pumpAndSettle();
        expect(
          find.text('O grupo atingiu o limite de 20 membros.'),
          findsOneWidget,
        );
      });
    });

    testWidgets('todos os amigos já no grupo avisa', (tester) async {
      final api = groupApi()..friends = [person('f1', 'Amigo 1')];
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.text('Adicionar membros'));
        await tester.pumpAndSettle();
        expect(
          find.text('Todos os seus amigos já estão no grupo.'),
          findsOneWidget,
        );
      });
    });

    testWidgets('sair do grupo confirma, remove a si mesmo e volta à lista', (
      tester,
    ) async {
      final api = groupApi();
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        await tester.tap(find.text('Sair do grupo'));
        await tester.pumpAndSettle();
        expect(find.text('Sair do grupo?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Sair'));
        await tester.pumpAndSettle();
        expect(
          api.requests.firstWhere((r) => r.method == 'DELETE').url.path,
          '/conversations/g1/members/me',
        );
        expect(find.text('CONVERSAS'), findsOneWidget);
      });
    });

    testWidgets('grupo inexistente mostra aviso', (tester) async {
      await pumpChat(tester, groupApi(), '/chats/zzz/details', (_) async {
        expect(find.text('Este grupo não existe mais.'), findsOneWidget);
      });
    });

    testWidgets('erro de carga oferece Tentar novamente', (tester) async {
      final api = groupApi()..failConversations = true;
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        expect(find.text('Não foi possível carregar o grupo.'), findsOneWidget);
        api.failConversations = false;
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Time'), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      final api = groupApi()
        ..conversations = [
          conversation(
            'g1',
            kind: 'group',
            title: 'Um grupo com um título muito comprido para o teste',
            members: [
              {'profileId': meId, 'displayName': 'Eu Mesmo'},
              {
                'profileId': 'f1',
                'displayName': 'Amigo com nome extremamente comprido',
              },
            ],
          ),
        ];
      await pumpChat(tester, api, '/chats/g1/details', (_) async {
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });
}
