import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/friends/presentation/friend_progress_screen.dart';

Map<String, dynamic> _progress(String name) => {
  'profileId': name,
  'displayName': name,
  'username': name.toLowerCase(),
  'totalScore': 32,
  'stage': {'metal': 'silver', 'number': 2},
  'streakDays': 3,
  'longestStreak': 5,
  'totalWorkouts': 12,
  'achievementsUnlocked': 2,
  'sports': [
    {'sport': 'running', 'weightPercent': 75},
  ],
  'weeks': [
    {'weekStart': '2026-10-05', 'workouts': 3},
  ],
};

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) handler,
    Future<void> Function(GoRouter) body, {
    double scale = 1,
    bool settleProgress = true,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'qa',
    });
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/friends',
      routes: [
        GoRoute(
          path: '/friends',
          builder: (_, _) => const Scaffold(body: Text('Amigos')),
        ),
        GoRoute(
          path: '/friends/:id/progress',
          builder: (_, state) =>
              FriendProgressScreen(profileId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/chats/:id',
          builder: (_, _) => const Scaffold(body: Text('Chat aberto')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          child: MaterialApp.router(
            theme: AppTheme.dark,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/friends/f/progress');
      if (settleProgress) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      await body(router);
    }, () => MockClient(handler));
  }

  testWidgets('data, chart semantics and chat navigation', (tester) async {
    final requests = <String>[];
    await pump(
      tester,
      (request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path == '/friends/f/progress') {
          return http.Response(jsonEncode(_progress('Ana')), 200);
        }
        if (request.url.path == '/me/progress') {
          return http.Response(jsonEncode(_progress('Você')), 200);
        }
        if (request.url.path == '/conversations') {
          return http.Response('{"id":"chat-1"}', 201);
        }
        throw StateError('Unexpected ${request.url.path}');
      },
      (router) async {
        expect(find.text('PRATA 2'), findsOneWidget);
        expect(find.text('Corrida 75%'), findsOneWidget);
        final semantics = tester.ensureSemantics();
        expect(
          find.bySemanticsLabel(
            RegExp('Treinos por semana nas últimas 8 semanas'),
          ),
          findsOneWidget,
        );
        semantics.dispose();
        await tester.ensureVisible(find.text('ABRIR CHAT'));
        await tester.tap(find.text('ABRIR CHAT'));
        await tester.pumpAndSettle();
        expect(find.text('Chat aberto'), findsOneWidget);
        expect(requests, contains('POST /conversations'));
      },
    );
  });

  testWidgets('404 shows unavailable friend with back action', (tester) async {
    await pump(
      tester,
      (request) async => request.url.path == '/friends/f/progress'
          ? http.Response('{"code":"friend_not_found"}', 404)
          : http.Response(jsonEncode(_progress('Você')), 200),
      (_) async {
        expect(
          find.text('Este amigo não está mais disponível.'),
          findsOneWidget,
        );
        expect(find.text('VOLTAR'), findsOneWidget);
        expect(find.text('TENTAR NOVAMENTE'), findsNothing);
      },
    );
  });

  testWidgets('shows loading until the friend responds', (tester) async {
    final pending = Completer<http.Response>();
    await pump(
      tester,
      (request) async {
        if (request.url.path == '/friends/f/progress') return pending.future;
        return http.Response(jsonEncode(_progress('Você')), 200);
      },
      (_) async {
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        pending.complete(http.Response(jsonEncode(_progress('Ana')), 200));
        await tester.pumpAndSettle();
        expect(find.text('PRATA 2'), findsOneWidget);
      },
      settleProgress: false,
    );
  });

  testWidgets('error retries and loads friend', (tester) async {
    var calls = 0;
    await pump(
      tester,
      (request) async {
        if (request.url.path == '/friends/f/progress') {
          calls++;
          return calls == 1
              ? http.Response('{"code":"failure"}', 500)
              : http.Response(jsonEncode(_progress('Ana')), 200);
        }
        return http.Response(jsonEncode(_progress('Você')), 200);
      },
      (_) async {
        expect(
          find.text('Não foi possível carregar os dados. Tente novamente.'),
          findsOneWidget,
        );
        await tester.tap(find.text('TENTAR NOVAMENTE'));
        await tester.pumpAndSettle();
        expect(find.text('PRATA 2'), findsOneWidget);
        expect(calls, 2);
      },
    );
  });

  testWidgets('remove friendship only after confirmation', (tester) async {
    var deletes = 0;
    await pump(
      tester,
      (request) async {
        if (request.method == 'DELETE') {
          deletes++;
          return http.Response('', 204);
        }
        return http.Response(
          jsonEncode(
            _progress(request.url.path == '/me/progress' ? 'Você' : 'Ana'),
          ),
          200,
        );
      },
      (router) async {
        await tester.ensureVisible(find.text('REMOVER AMIZADE'));
        await tester.tap(find.text('REMOVER AMIZADE'));
        await tester.pumpAndSettle();
        expect(deletes, 0);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('REMOVER AMIZADE'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remover'));
        await tester.pumpAndSettle();
        expect(deletes, 1);
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/friends',
        );
      },
    );
  });

  testWidgets('200% text scale and chart have no overflow', (tester) async {
    await pump(
      tester,
      (request) async => http.Response(
        jsonEncode(
          _progress(request.url.path == '/me/progress' ? 'Você' : 'Ana'),
        ),
        200,
      ),
      (_) async {
        await tester.scrollUntilVisible(
          find.byType(WeeklyComparisonChart),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(WeeklyComparisonChart), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      scale: 2,
    );
  });
}
