import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/achievements/application/achievements_providers.dart';
import 'package:limit_breaker/features/achievements/domain/official_achievements.dart';
import 'package:limit_breaker/features/achievements/presentation/achievements_screen.dart';
import 'package:limit_breaker/features/dashboard/presentation/dashboard_screen.dart';
import 'package:limit_breaker/features/friends/application/friends_providers.dart';
import 'package:limit_breaker/features/profile/presentation/profile_screen.dart';
import 'package:limit_breaker/features/ranking/application/ranking_providers.dart';
import 'package:limit_breaker/features/ranking/domain/official_ranking.dart';
import 'package:limit_breaker/features/schedule/application/schedule_providers.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

OfficialAchievement _a(String id, String title, int current, int target) =>
    OfficialAchievement(
      id: id,
      title: title,
      description: 'desc $id',
      points: 5,
      current: current,
      target: target,
    );

final _none = [_a('a', 'Primeiro treino', 0, 1), _a('b', 'Dez treinos', 0, 10)];
final _some = [
  _a('a', 'Primeiro treino', 1, 1),
  _a('b', 'Sequência de 3 dias', 3, 3),
  _a('c', 'Dez treinos', 3, 10),
];

OfficialRanking _ranking({double? score}) => OfficialRanking(
  totalScore: score ?? 0,
  baseScore: score ?? 0,
  achievementPoints: 0,
  achievementBonus: 0,
  provisional: true,
  stage: const StageInfo(label: 'Ferro 1', metal: 'iron', number: 1),
  categories: score == null
      ? const []
      : const [
          SportScore(
            sport: 'strength',
            weightPercent: 75,
            activity: 50,
            level: 50,
            score: 50,
          ),
        ],
);

List<Override> _overrides(
  Future<List<OfficialAchievement>> Function() achievements, {
  double? score,
}) => [
  officialAchievementsProvider.overrideWith((_) => achievements()),
  checkpointsProvider.overrideWith((_) async => []),
  officialRankingProvider.overrideWith((_) async => _ranking(score: score)),
  todayWorkoutProvider.overrideWith((_) async => null),
  todayRoutinesProvider.overrideWith((_) async => []),
  pendingInvitesPollingProvider.overrideWith((_) => Stream.value([])),
  muscleAttributesProvider.overrideWith((_) async => []),
  categoryAttributesProvider.overrideWith((_) async => []),
  profileStatsProvider.overrideWith(
    (_) async => throw StateError('sem estatísticas'),
  ),
  myProfileProvider.overrideWith((_) async => <String, dynamic>{}),
];

Future<GoRouter> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  String start = '/',
  Widget? home,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: home),
      ),
      GoRoute(
        path: '/achievements',
        builder: (_, _) => const AchievementsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: overrides,
      child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

String _path(GoRouter r) =>
    r.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  group('tela de Conquistas', () {
    testWidgets('sem treinos: lista vazia e contagem 0', (tester) async {
      await _pump(
        tester,
        _overrides(() async => _none),
        start: '/achievements',
      );
      expect(find.text('Nenhuma conquista desbloqueada ainda'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0/1 · +5 PTS'), findsOneWidget);
      expect(find.text('0/10 · +5 PTS'), findsOneWidget);
    });

    testWidgets('com desbloqueadas: lista e pontos batem', (tester) async {
      await _pump(
        tester,
        _overrides(() async => _some),
        start: '/achievements',
      );
      expect(find.text('Primeiro treino'), findsOneWidget);
      expect(find.text('Sequência de 3 dias'), findsOneWidget);
      expect(find.text('OFICIAL · +5 PTS'), findsNWidgets(2));
      expect(find.text('10'), findsOneWidget); // 2 x 5 pontos
      expect(find.text('3/10 · +5 PTS'), findsOneWidget);
      expect(find.text('Nenhuma conquista desbloqueada ainda'), findsNothing);
    });

    testWidgets('erro mostra Tentar novamente e recarrega', (tester) async {
      var calls = 0;
      await _pump(
        tester,
        _overrides(() async {
          if (calls++ == 0) throw StateError('falha');
          return _some;
        }),
        start: '/achievements',
      );
      expect(
        find.text('Não foi possível carregar suas conquistas.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Sequência de 3 dias'), findsOneWidget);
      expect(calls, 2);
    });
  });

  group('Perfil', () {
    testWidgets('mostra VER TODAS com X de N e abre /achievements', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _overrides(() async => _some),
        home: const ProfileScreen(),
      );
      expect(find.text('2 de 3 desbloqueadas'), findsOneWidget);
      expect(find.text('Primeiro treino'), findsOneWidget);
      await tester.ensureVisible(find.text('VER TODAS AS CONQUISTAS'));
      await tester.tap(find.text('VER TODAS AS CONQUISTAS'));
      await tester.pumpAndSettle();
      expect(_path(router), '/achievements');
      expect(find.byType(AchievementsScreen), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(_path(router), '/');
    });

    testWidgets('sem treinos: 0 de N e estado vazio', (tester) async {
      await _pump(
        tester,
        _overrides(() async => _none),
        home: const ProfileScreen(),
      );
      expect(find.text('Nenhuma conquista liberada'), findsOneWidget);
      expect(find.text('0 de 2 desbloqueadas'), findsOneWidget);
    });

    testWidgets('erro mostra TENTAR NOVAMENTE e recarrega', (tester) async {
      var calls = 0;
      await _pump(
        tester,
        _overrides(() async {
          if (calls++ == 0) throw StateError('falha');
          return _some;
        }),
        home: const ProfileScreen(),
      );
      expect(
        find.text('Não foi possível carregar as conquistas.'),
        findsOneWidget,
      );
      await tester.tap(find.text('TENTAR NOVAMENTE'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 3 desbloqueadas'), findsOneWidget);
    });
  });

  group('Dashboard', () {
    testWidgets('item CONQUISTAS abre /achievements e volta', (tester) async {
      final router = await _pump(
        tester,
        _overrides(() async => _some),
        home: const DashboardScreen(),
      );
      await tester.ensureVisible(find.text('CONQUISTAS'));
      await tester.tap(find.text('CONQUISTAS'));
      await tester.pumpAndSettle();
      expect(_path(router), '/achievements');
      expect(find.byType(AchievementsScreen), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(_path(router), '/');
      expect(find.byType(DashboardScreen), findsOneWidget);
    });

    testWidgets('card de ranking sem pontuação', (tester) async {
      await _pump(
        tester,
        _overrides(() async => _none),
        home: const DashboardScreen(),
      );
      expect(find.text('SEM PONTUAÇÃO'), findsOneWidget);
      expect(
        find.text('Registre um treino para entrar no ranking.'),
        findsOneWidget,
      );
      expect(find.text('POSIÇÃO GLOBAL'), findsNothing);
      expect(find.textContaining('Primeira pessoa'), findsNothing);
      expect(find.text('#1'), findsNothing);
    });

    testWidgets('card de ranking com pontuação', (tester) async {
      await _pump(
        tester,
        _overrides(() async => _some, score: 42.5),
        home: const DashboardScreen(),
      );
      expect(find.text('SUA PONTUAÇÃO'), findsOneWidget);
      expect(find.text('42.5 pontos · Ferro 1 · provisório'), findsOneWidget);
      expect(find.text('SEM PONTUAÇÃO'), findsNothing);
    });
  });
}
