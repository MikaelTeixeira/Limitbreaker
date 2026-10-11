import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/ranking/presentation/ranking_screen.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) handler,
    Future<void> Function() body,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'qa',
    });
    await tester.binding.setSurfaceSize(const Size(390, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          child: MaterialApp(theme: AppTheme.dark, home: RankingScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(handler));
  }

  testWidgets('MEU RANKING shows official score and provisional notice', (
    tester,
  ) async {
    await pump(
      tester,
      (request) async => http.Response(
        jsonEncode({
          'totalScore': 42.5,
          'baseScore': 40,
          'achievementPoints': 25,
          'achievementBonus': 2.5,
          'provisional': true,
          'stage': {'metal': 'gold', 'number': 2},
          'categories': [
            {
              'sport': 'running',
              'weightPercent': 75,
              'activity': 30,
              'level': 20,
              'score': 35,
            },
          ],
        }),
        200,
      ),
      () async {
        expect(find.text('MEU RANKING'), findsOneWidget);
        expect(find.text('42.5'), findsOneWidget);
        expect(find.text('Ranking provisório'), findsOneWidget);
        expect(find.text('OURO 2'), findsOneWidget);
        expect(find.text('Corrida'), findsOneWidget);
      },
    );
  });

  testWidgets('MEU RANKING error retries and displays the final result', (
    tester,
  ) async {
    var calls = 0;
    await pump(
      tester,
      (request) async {
        calls++;
        return calls == 1
            ? http.Response('{"code":"server_error"}', 500)
            : http.Response(
                '{"totalScore":12,"stage":{"metal":"iron","number":1}}',
                200,
              );
      },
      () async {
        expect(
          find.text('Não foi possível carregar o seu ranking.'),
          findsOneWidget,
        );
        await tester.tap(find.text('TENTAR NOVAMENTE'));
        await tester.pumpAndSettle();
        expect(find.text('12.0'), findsOneWidget);
        expect(calls, 2);
      },
    );
  });

  testWidgets('AMIGOS uses official score order and stage labels', (
    tester,
  ) async {
    await pump(
      tester,
      (request) async {
        if (request.url.path == '/friends') {
          return http.Response(
            jsonEncode({
              'me': {
                'profileId': 'me',
                'displayName': 'Eu',
                'username': 'me',
                'streakDays': 2,
                'totalScore': 10,
              },
              'items': [
                {
                  'profileId': 'a',
                  'displayName': 'Ana',
                  'username': 'ana',
                  'streakDays': 0,
                  'totalScore': 20,
                  'stage': {'metal': 'silver', 'number': 2},
                },
                {
                  'profileId': 'b',
                  'displayName': 'Beto',
                  'username': 'beto',
                  'streakDays': 4,
                  'totalScore': 10,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      },
      () async {
        await tester.tap(find.text('AMIGOS'));
        await tester.pumpAndSettle();
        final names = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.title as Text).data)
            .where((name) => name == 'Ana' || name == 'Beto' || name == 'Você')
            .toList();
        expect(names, ['Ana', 'Beto', 'Você']);
        expect(find.text('Prata 2 · sequência 0'), findsOneWidget);
        expect(find.textContaining('OFICIAL'), findsWidgets);
      },
    );
  });

  testWidgets('AMIGOS shows empty state', (tester) async {
    await pump(
      tester,
      (request) async => http.Response(
        jsonEncode({
          'me': {
            'profileId': 'me',
            'displayName': 'Eu',
            'username': 'me',
            'streakDays': 0,
          },
          'items': [],
        }),
        200,
      ),
      () async {
        await tester.tap(find.text('AMIGOS'));
        await tester.pumpAndSettle();
        expect(find.text('Nenhum amigo adicionado'), findsOneWidget);
      },
    );
  });
}
