import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/achievements/application/achievements_providers.dart';
import 'package:limit_breaker/features/auth/presentation/access_screens.dart';
import 'package:limit_breaker/features/onboarding/application/onboarding_service.dart';
import 'package:limit_breaker/features/onboarding/presentation/entry_screens.dart';
import 'package:limit_breaker/features/onboarding/presentation/onboarding_screen.dart';
import 'package:limit_breaker/features/profile/application/initial_stage_provider.dart';
import 'package:limit_breaker/features/profile/domain/profile_stats.dart';
import 'package:limit_breaker/features/profile/presentation/profile_screen.dart';
import 'package:limit_breaker/features/ranking/application/ranking_providers.dart';
import 'package:limit_breaker/features/ranking/domain/official_ranking.dart';
import 'package:limit_breaker/features/ranking/presentation/ranking_screen.dart';
import 'package:limit_breaker/features/workouts/application/routine_providers.dart';
import 'package:limit_breaker/features/workouts/presentation/workout_registration_screen.dart';
import 'package:limit_breaker/features/workouts/presentation/workouts_screens.dart';
import 'package:limit_breaker/shared/data/local_api.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

class _ProfileService extends OnboardingService {
  _ProfileService() : super(LocalApi.instance);
  @override
  Future<Map<String, dynamic>> currentProfile() async => {
    'age': 30,
    'height_cm': 170,
    'weight_kg': 70,
  };
}

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    List<Override> overrides = const [],
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Login fits at 200%', (tester) async {
    await show(tester, const LoginScreen());
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'ENTRAR')).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('Welcome fits at 200%', (tester) async {
    await show(tester, const WelcomeScreen());
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'COMEÇAR')).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('Ranking fits at 200%', (tester) async {
    await show(
      tester,
      const RankingScreen(),
      overrides: [
        officialRankingProvider.overrideWith(
          (_) async => const OfficialRanking(
            totalScore: 0,
            baseScore: 0,
            achievementPoints: 0,
            achievementBonus: 0,
            provisional: true,
            stage: StageInfo(label: '', metal: ''),
            categories: [],
          ),
        ),
      ],
    );
    expect(tester.takeException(), isNull);
    expect(find.text('MEU RANKING'), findsOneWidget);
  });

  testWidgets('Profile fits at 200%', (tester) async {
    await show(
      tester,
      const ProfileScreen(),
      overrides: [
        myProfileProvider.overrideWith((_) async => {'display_name': 'Ana'}),
        profileStatsProvider.overrideWith((_) async => ProfileStats.empty),
        muscleAttributesProvider.overrideWith((_) async => []),
        categoryAttributesProvider.overrideWith((_) async => []),
        officialAchievementsProvider.overrideWith((_) async => []),
        unlockedAchievementsCountProvider.overrideWith((_) async => 0),
        initialStageProvider.overrideWith((_) async => null),
      ],
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byTooltip('Editar perfil')).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('Workouts fit at 200%', (tester) async {
    await show(
      tester,
      const WorkoutsScreen(),
      overrides: [
        workoutPlansProvider.overrideWith((_) async => []),
        workoutSessionsProvider.overrideWith((_) async => []),
        savedRoutinesProvider.overrideWith((_) async => []),
        lastStrengthWorkoutProvider.overrideWith((_) async => null),
      ],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Workout registration fits at 200%', (tester) async {
    await show(tester, const WorkoutRegistrationScreen());
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.widgetWithText(ListTile, 'Musculação')).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('Onboarding step 1 fits at 200%', (tester) async {
    await show(
      tester,
      const OnboardingScreen(existingAccount: true),
      overrides: [
        onboardingServiceProvider.overrideWithValue(_ProfileService()),
      ],
    );
    expect(find.text('ETAPA 1 / 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'CONTINUAR')).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('Onboarding questionnaires fit at 200%', (tester) async {
    await show(
      tester,
      const OnboardingScreen(existingAccount: true),
      overrides: [
        onboardingServiceProvider.overrideWithValue(_ProfileService()),
      ],
    );
    // Step 1 has its own regression test; navigate to questionnaire pages.
    tester.takeException();
    final pages = tester.widget<PageView>(find.byType(PageView));
    pages.controller!.jumpToPage(3);
    await tester.pumpAndSettle();
    expect(find.text('ETAPA 4 / 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    pages.controller!.jumpToPage(4);
    await tester.pumpAndSettle();
    expect(find.text('ETAPA 5 / 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
