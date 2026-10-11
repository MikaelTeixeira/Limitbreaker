import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/friends/presentation/friends_screen.dart';
import 'package:limit_breaker/features/friends/presentation/friends_widgets.dart';

import 'friends_fake_api.dart';

void main() {
  group('tela Amigos', () {
    testWidgets('estado vazio', (tester) async {
      await pumpWithApi(
        tester,
        FakeFriendsApi(),
        const FriendsScreen(),
        () async {
          expect(find.text('Nenhum amigo ainda'), findsOneWidget);
        },
      );
    });

    testWidgets('erro mostra mensagem e Tentar novamente recarrega', (
      tester,
    ) async {
      final api = FakeFriendsApi()..failFriends = true;
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        expect(
          find.text('Não foi possível carregar os amigos.'),
          findsOneWidget,
        );
        api.failFriends = false;
        api.friends = [person('a', 'Ana', workouts: 3)];
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Ana'), findsOneWidget);
        expect(api.friendsCalls, 2);
      });
    });

    testWidgets('lista ordenada com o usuário destacado', (tester) async {
      final api = FakeFriendsApi()
        ..friends = [
          person('a', 'Ana', workouts: 1, score: 1),
          person('b', 'Bruno', workouts: 9, streak: 1, score: 9),
          person('c', 'Caio', workouts: 4, streak: 5, score: 4),
        ];
      api.me['totalScore'] = 4;
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        // Eu: 4 treinos, sequência 2 => atrás de Bruno e Caio (4, seq 5).
        final names = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => (t.title as Text).data)
            .where((t) => t != null)
            .toList();
        expect(names, ['Bruno', 'Caio', 'Eu Mesmo (você)', 'Ana']);
        expect(
          find.text('Sem estágio · 9.0 pts · sequência 1'),
          findsOneWidget,
        );
        expect(
          find.text('Sem estágio · 1.0 pts · sequência 0'),
          findsOneWidget,
        );
        // Só os amigos têm botão de remover.
        expect(find.byTooltip('Remover Bruno'), findsOneWidget);
        expect(find.byTooltip('Remover Eu Mesmo'), findsNothing);
        // Destaque: card do usuário com borda.
        final card = tester.widget<Card>(
          find.ancestor(
            of: find.text('Eu Mesmo (você)'),
            matching: find.byType(Card),
          ),
        );
        expect(card.shape, isA<RoundedRectangleBorder>());
      });
    });

    testWidgets('aceitar convite envia POST e move para amigos', (
      tester,
    ) async {
      final api = FakeFriendsApi()..invites = [invite('i1', 'Diana')];
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        expect(find.text('Quer entrar no seu círculo'), findsOneWidget);
        await tester.tap(find.text('ACEITAR'));
        await tester.pumpAndSettle();
        expect(
          api.requests.any(
            (r) =>
                r.method == 'POST' &&
                r.url.path == '/friends/requests/i1/accept',
          ),
          isTrue,
        );
        expect(find.text('Diana entrou no seu círculo.'), findsOneWidget);
        expect(find.text('ACEITAR'), findsNothing);
        expect(find.text('Diana'), findsWidgets);
      });
    });

    testWidgets('recusar convite envia POST e remove o convite', (
      tester,
    ) async {
      final api = FakeFriendsApi()..invites = [invite('i1', 'Diana')];
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        await tester.tap(find.text('RECUSAR'));
        await tester.pumpAndSettle();
        expect(
          api.requests.any((r) => r.url.path == '/friends/requests/i1/decline'),
          isTrue,
        );
        expect(find.text('Convite de Diana recusado.'), findsOneWidget);
        expect(find.text('RECUSAR'), findsNothing);
        expect(find.text('Nenhum amigo ainda'), findsOneWidget);
      });
    });

    testWidgets('convite enviado só mostra aguardando', (tester) async {
      final api = FakeFriendsApi()
        ..invites = [invite('i2', 'Enzo', direction: 'sent')];
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        expect(
          find.text('Convite enviado · aguardando aceite'),
          findsOneWidget,
        );
        expect(find.text('ACEITAR'), findsNothing);
      });
    });

    testWidgets('convite já inexistente mostra mensagem em português', (
      tester,
    ) async {
      final api = FakeFriendsApi()
        ..invites = [invite('i1', 'Diana')]
        ..writeError = 'request_not_found';
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        await tester.tap(find.text('ACEITAR'));
        await tester.pumpAndSettle();
        expect(find.text('Este convite não existe mais.'), findsOneWidget);
        expect(find.textContaining('CRU'), findsNothing);
      });
    });

    testWidgets('remover amigo pede confirmação e envia DELETE', (
      tester,
    ) async {
      final api = FakeFriendsApi()..friends = [person('a', 'Ana', workouts: 3)];
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        await tester.tap(find.byTooltip('Remover Ana'));
        await tester.pumpAndSettle();
        expect(find.text('Remover amigo?'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);

        await tester.tap(find.byTooltip('Remover Ana'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Remover'));
        await tester.pumpAndSettle();
        final del = api.requests.firstWhere((r) => r.method == 'DELETE');
        expect(del.url.path, '/friends/a');
        expect(find.text('Ana foi removido.'), findsOneWidget);
        expect(find.text('Nenhum amigo ainda'), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      final api = FakeFriendsApi()
        ..friends = [
          person(
            'a',
            'Ana Beatriz de Albuquerque e Souza',
            workouts: 12,
            streak: 30,
          ),
          person('b', 'Bruno', workouts: 1),
        ]
        ..invites = [invite('i1', 'Diana Carolina Fernandes de Oliveira Lima')];
      await pumpWithApi(tester, api, const FriendsScreen(), () async {
        expect(find.text('ACEITAR'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });

  group('folha Adicionar amigo', () {
    Widget host() => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showAddFriendSheet(context),
            child: const Text('ABRIR'),
          ),
        ),
      ),
    );

    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('ABRIR'));
      await tester.pumpAndSettle();
    }

    testWidgets('mostra o código real e copia para a área de transferência', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpWithApi(tester, FakeFriendsApi(), host(), () async {
        await open(tester);
        expect(find.text(myCode), findsOneWidget);
        await tester.tap(find.byTooltip('Copiar código'));
        await tester.pumpAndSettle();
        expect(copied, myCode);
        expect(find.text('Código copiado.'), findsOneWidget);
      });
    });

    testWidgets('falha ao carregar o código oferece Tentar novamente', (
      tester,
    ) async {
      final api = FakeFriendsApi()..failCode = true;
      await pumpWithApi(tester, api, host(), () async {
        await open(tester);
        expect(
          find.text('Não foi possível carregar seu código.'),
          findsOneWidget,
        );
        api.failCode = false;
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text(myCode), findsOneWidget);
      });
    });

    testWidgets('código inválido não envia e mostra mensagem', (tester) async {
      final api = FakeFriendsApi();
      await pumpWithApi(tester, api, host(), () async {
        await open(tester);
        for (final bad in ['abc', 'LB-OOOO1111', '']) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.tap(find.text('ENVIAR CONVITE'));
          await tester.pumpAndSettle();
          expect(
            find.text('Código inválido. Confira e tente novamente.'),
            findsOneWidget,
            reason: '"$bad"',
          );
        }
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      });
    });

    testWidgets('código válido (minúsculas) é normalizado e enviado', (
      tester,
    ) async {
      final api = FakeFriendsApi();
      await pumpWithApi(tester, api, host(), () async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '  lb-zzzzzzzz ');
        await tester.tap(find.text('ENVIAR CONVITE'));
        await tester.pumpAndSettle();
        final post = api.requests.firstWhere((r) => r.method == 'POST');
        expect(post.body, '{"code":"LB-ZZZZZZZZ"}');
        expect(find.text('Convite enviado.'), findsOneWidget);
        expect(find.text('Adicionar amigo'.toUpperCase()), findsNothing);
      });
    });

    final failures = {
      404: ('code_not_found', 'Nenhum usuário encontrado com esse código.'),
      409: ('already_friends', 'Vocês já são amigos.'),
      429: (
        'rate_limited',
        'Muitas tentativas. Aguarde um pouco e tente de novo.',
      ),
    };
    failures.forEach((status, spec) {
      testWidgets('HTTP $status ${spec.$1} mostra mensagem em português', (
        tester,
      ) async {
        final api = FakeFriendsApi()
          ..sendStatus = status
          ..sendCode = spec.$1;
        await pumpWithApi(tester, api, host(), () async {
          await open(tester);
          await tester.enterText(find.byType(TextField), 'LB-ZZZZZZZZ');
          await tester.tap(find.text('ENVIAR CONVITE'));
          await tester.pumpAndSettle();
          expect(find.text(spec.$2), findsOneWidget);
          expect(find.textContaining('MENSAGEM CRUA'), findsNothing);
          expect(find.textContaining(spec.$1), findsNothing);
          // A folha continua aberta para corrigir o código.
          expect(find.text('ENVIAR CONVITE'), findsOneWidget);
        });
      });
    });

    testWidgets('429 com corpo não JSON ainda mostra mensagem genérica', (
      tester,
    ) async {
      // Proxy devolvendo texto puro não pode vazar como exceção crua.
      final api = FakeFriendsApi()
        ..sendStatus = 429
        ..sendRaw = 'Too Many Requests';
      await pumpWithApi(tester, api, host(), () async {
        await open(tester);
        await tester.enterText(find.byType(TextField), 'LB-ZZZZZZZZ');
        await tester.tap(find.text('ENVIAR CONVITE'));
        await tester.pumpAndSettle();
        expect(
          find.text('Não foi possível concluir a ação. Tente novamente.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      await pumpWithApi(tester, FakeFriendsApi(), host(), () async {
        await open(tester);
        expect(find.text(myCode), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });

  group('folha de convites (sino)', () {
    testWidgets('estado vazio', (tester) async {
      await pumpWithApi(
        tester,
        FakeFriendsApi(),
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showInvitesSheet(context),
              child: const Text('ABRIR'),
            ),
          ),
        ),
        () async {
          await tester.tap(find.text('ABRIR'));
          await tester.pumpAndSettle();
          expect(find.text('Nenhum convite pendente'), findsOneWidget);
        },
      );
    });
  });
}
