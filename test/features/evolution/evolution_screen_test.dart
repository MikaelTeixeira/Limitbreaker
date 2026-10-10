import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/evolution/application/evolution_provider.dart';
import 'package:limit_breaker/features/evolution/domain/weekly_evolution.dart';
import 'package:limit_breaker/features/evolution/presentation/evolution_screen.dart';

Future<void> pump(
  WidgetTester tester,
  List<WeekEvolution> weeks, {
  double scale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [weeklyEvolutionProvider.overrideWith((ref) async => weeks)],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const EvolutionScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<WeekEvolution> sample() => [
  for (var i = 0; i < 8; i++)
    WeekEvolution(
      weekStart: DateTime(2026, 8, 24 + 7 * i),
      workouts: i == 7 ? 3 : i % 3,
      volume: i == 7 ? 12500 : 800.0 * i,
      volumeChangePercent: i == 0 ? null : 10.0 * i,
    ),
];

void main() {
  testWidgets('estado vazio', (tester) async {
    await pump(tester, [
      for (var i = 0; i < 8; i++)
        WeekEvolution(
          weekStart: DateTime(2026, 8, 24 + 7 * i),
          workouts: 0,
          volume: 0,
        ),
    ]);
    expect(
      find.textContaining('Nenhum treino nas últimas 8 semanas'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('com dados sem overflow (fonte ${scale * 100}%)', (
      tester,
    ) async {
      await pump(tester, sample(), scale: scale);
      expect(find.text('TREINOS POR SEMANA'), findsOneWidget);
      expect(find.textContaining('12,5 mil kg'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('sem base anterior'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('sem base anterior'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Semantics do gráfico descreve as semanas', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, sample());
    expect(
      find.bySemanticsLabel(
        RegExp(r'Gráfico de treinos por semana.*semana de 24/08: 0 treinos'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
