import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/friends/application/friends_providers.dart';
import 'package:limit_breaker/features/dashboard/presentation/dashboard_screen.dart';
import 'package:limit_breaker/features/shell/presentation/main_shell.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/ranking/application/ranking_providers.dart';
import 'package:limit_breaker/features/ranking/domain/official_ranking.dart';

void main() {
  testWidgets('Dashboard mobile mantém referência visual', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        // Sem o laço de 30 s do sino (deixaria um timer pendente no teste).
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
          pendingInvitesPollingProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const MainShell(index: 0, child: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MainShell),
      matchesGoldenFile('goldens/dashboard.png'),
    );
  });
}
