import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/dashboard/presentation/dashboard_screen.dart';
import 'package:limit_breaker/features/evolution/application/evolution_provider.dart';
import 'package:limit_breaker/features/evolution/domain/weekly_evolution.dart';
import 'package:limit_breaker/features/friends/application/friends_providers.dart';
import 'package:limit_breaker/features/profile/domain/profile_stats.dart';
import 'package:limit_breaker/features/ranking/application/ranking_providers.dart';
import 'package:limit_breaker/features/ranking/domain/official_ranking.dart';
import 'package:limit_breaker/features/schedule/application/schedule_providers.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

const _ranking = OfficialRanking(
  totalScore: 42,
  baseScore: 42,
  achievementPoints: 0,
  achievementBonus: 0,
  provisional: false,
  stage: StageInfo(label: 'Ferro 1', metal: 'iron', number: 1),
  categories: [],
);

void main() {
  Future<void> pumpDashboard(
    WidgetTester tester, {
    required ProfileStats stats,
    required List<WeekEvolution> evolution,
    required OfficialRanking ranking,
    required String name,
    double scale = 1,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStatsProvider.overrideWith((_) async => stats),
          weeklyEvolutionProvider.overrideWith((_) async => evolution),
          officialRankingProvider.overrideWith((_) async => ranking),
          myProfileProvider.overrideWith((_) async => {'display_name': name}),
          todayWorkoutProvider.overrideWith((_) async => null),
          todayRoutinesProvider.overrideWith((_) async => []),
          receivedInvitesCountProvider.overrideWith((_) => 0),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new user sees honest empty state and free workout', (
    tester,
  ) async {
    await pumpDashboard(
      tester,
      stats: ProfileStats.empty,
      evolution: const [],
      ranking: const OfficialRanking(
        totalScore: 0,
        baseScore: 0,
        achievementPoints: 0,
        achievementBonus: 0,
        provisional: true,
        stage: StageInfo(label: '', metal: ''),
        categories: [],
      ),
      name: '',
    );
    expect(find.text('SEU PRIMEIRO TREINO'), findsOneWidget);
    expect(find.text('INICIAR TREINO LIVRE'), findsOneWidget);
    expect(find.text('sem base'), findsOneWidget);
    expect(
      tester
          .widget<Card>(
            find
                .ancestor(
                  of: find.text('INICIAR TREINO LIVRE'),
                  matching: find.byType(Card),
                )
                .first,
          )
          .color,
      AppColors.gold,
    );
    await tester.scrollUntilVisible(
      find.text('SEM PONTUAÇÃO'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SEM PONTUAÇÃO'), findsOneWidget);
  });

  testWidgets('real stats, evolution and ranking drive Dashboard', (
    tester,
  ) async {
    await pumpDashboard(
      tester,
      stats: const ProfileStats(
        totalWorkouts: 7,
        streakDays: 3,
        muscles: [],
        categories: [],
      ),
      evolution: [
        WeekEvolution(
          weekStart: DateTime(2026, 10, 5),
          workouts: 2,
          volume: 125,
          volumeChangePercent: 25,
        ),
      ],
      ranking: _ranking,
      name: 'Ana Teste',
    );
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'BOM DIA'
        : hour < 18
        ? 'BOA TARDE'
        : 'BOA NOITE';
    expect(find.text('$greeting, Ana.'), findsOneWidget);
    expect(find.text('TREINE NO SEU RITMO'), findsOneWidget);
    expect(find.text('SEU PRIMEIRO TREINO'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('3'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('+25%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('42.0 pontos · Ferro 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('42.0 pontos · Ferro 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('PERFIL E ATRIBUTOS'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('ATIVIDADES LOCAIS'), findsOneWidget);
    expect(find.text('EVOLUÇÃO DOS TREINOS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard has no overflow at 200% text scale', (tester) async {
    await pumpDashboard(
      tester,
      stats: ProfileStats.empty,
      evolution: const [],
      ranking: _ranking,
      name: 'Ana Teste',
      scale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
