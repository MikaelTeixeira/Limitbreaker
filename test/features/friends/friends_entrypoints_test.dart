import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/dashboard/presentation/dashboard_screen.dart';
import 'package:limit_breaker/features/ranking/presentation/ranking_screen.dart';

import 'friends_fake_api.dart';

Finder bell() => find.byTooltip('Notificações');

void main() {
  group('selo do sino no Dashboard', () {
    Widget home() => const Scaffold(body: DashboardScreen());

    testWidgets('sem convites não mostra selo', (tester) async {
      await pumpWithApi(tester, FakeFriendsApi(), home(), () async {
        expect(bell(), findsOneWidget);
        final badge = tester.widget<Badge>(find.byType(Badge));
        expect(badge.isLabelVisible, isFalse);
      });
    });

    testWidgets('mostra só convites recebidos e abre a folha', (tester) async {
      final api = FakeFriendsApi()
        ..invites = [
          invite('i1', 'Diana'),
          invite('i2', 'Enzo'),
          invite('i3', 'Fabi', direction: 'sent'),
        ];
      await pumpWithApi(tester, api, home(), () async {
        final badge = tester.widget<Badge>(find.byType(Badge));
        expect(badge.isLabelVisible, isTrue);
        expect((badge.label as Text).data, '2');
        expect(
          find.bySemanticsLabel('Notificações, 2 convites pendentes'),
          findsOneWidget,
        );

        await tester.tap(bell());
        await tester.pumpAndSettle();
        expect(find.text('Diana'), findsOneWidget);
        expect(find.text('Enzo'), findsOneWidget);
        expect(find.text('Fabi'), findsNothing, reason: 'enviado não notifica');
        expect(find.text('ACEITAR'), findsNWidgets(2));
      });
    });

    testWidgets('aceitar na folha reduz o selo', (tester) async {
      final api = FakeFriendsApi()..invites = [invite('i1', 'Diana')];
      await pumpWithApi(tester, api, home(), () async {
        expect(
          find.bySemanticsLabel('Notificações, 1 convite pendente'),
          findsOneWidget,
        );
        await tester.tap(bell());
        await tester.pumpAndSettle();
        await tester.tap(find.text('ACEITAR'));
        await tester.pumpAndSettle();
        expect(find.text('Nenhum convite pendente'), findsOneWidget);
        final badge = tester.widget<Badge>(find.byType(Badge));
        expect(badge.isLabelVisible, isFalse);
      });
    });

    testWidgets('falha ao buscar convites não mostra selo nem exceção', (
      tester,
    ) async {
      final api = FakeFriendsApi()..failInvites = true;
      await pumpWithApi(tester, api, home(), () async {
        final badge = tester.widget<Badge>(find.byType(Badge));
        expect(badge.isLabelVisible, isFalse);
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('aba AMIGOS do Ranking', () {
    Future<void> openFriendsTab(WidgetTester tester) async {
      await tester.tap(find.text('AMIGOS'));
      await tester.pumpAndSettle();
    }

    testWidgets('vazio', (tester) async {
      await pumpWithApi(
        tester,
        FakeFriendsApi(),
        const RankingScreen(),
        () async {
          await openFriendsTab(tester);
          expect(find.text('Nenhum amigo adicionado'), findsOneWidget);
          expect(find.text('SEM AMIGOS ADICIONADOS'), findsOneWidget);
        },
      );
    });

    testWidgets('com dados: ordenação, destaque e posição', (tester) async {
      final api = FakeFriendsApi()
        ..friends = [
          person('a', 'Ana', workouts: 1),
          person('b', 'Bruno', workouts: 9, streak: 1),
        ];
      await pumpWithApi(tester, api, const RankingScreen(), () async {
        await openFriendsTab(tester);
        expect(find.text('POSIÇÃO ENTRE 3 PESSOAS'), findsOneWidget);
        final titles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => t.title)
            .whereType<Text>()
            .map((t) => t.data)
            .toList();
        expect(titles.skipWhile((t) => t != 'Bruno').take(3), [
          'Bruno',
          'Você',
          'Ana',
        ]);
        expect(find.text('9 em 30 dias'), findsOneWidget);
        expect(find.text('Sequência 2'), findsOneWidget);
        // Posição do usuário é a 2ª.
        expect(find.text('#2'), findsOneWidget);
      });
    });

    testWidgets('erro de amigos oferece Tentar novamente', (tester) async {
      final api = FakeFriendsApi()..failFriends = true;
      await pumpWithApi(tester, api, const RankingScreen(), () async {
        await openFriendsTab(tester);
        expect(
          find.text('Não foi possível carregar os amigos.'),
          findsOneWidget,
        );
        api.failFriends = false;
        api.friends = [person('a', 'Ana', workouts: 1)];
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(find.text('Ana'), findsOneWidget);
      });
    });

    testWidgets('200% de fonte sem overflow', (tester) async {
      final api = FakeFriendsApi()
        ..friends = [
          person('a', 'Ana Beatriz de Albuquerque e Souza', workouts: 12),
        ];
      await pumpWithApi(tester, api, const RankingScreen(), () async {
        await openFriendsTab(tester);
        expect(tester.takeException(), isNull);
      }, scale: 2);
    });
  });
}
