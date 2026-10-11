import 'dart:convert';
import 'dart:io';

import 'package:limit_breaker_local_api/ranking/ranking_calculator.dart';
import 'package:test/test.dart';

void main() {
  final fixture =
      jsonDecode(File('test/fixtures/ranking_cases.json').readAsStringSync())
          as Map<String, dynamic>;

  group('casos calculados à mão (ranking_cases.json)', () {
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'] as String, () {
        final m = c['metrics'] as Map<String, dynamic>;
        final result = computeRanking(
          sports: [
            for (final s in (c['sports'] as List).cast<Map<String, dynamic>>())
              SportWeight(s['sport'] as String, s['weightPercent'] as int),
          ],
          performanceAnswers: (c['answers'] as Map?)?.cast<String, String>(),
          metrics: WorkoutMetrics(
            totalWorkouts: m['totalWorkouts'] as int,
            longestStreak: m['longestStreak'] as int,
            distinctMuscleGroups: m['distinctMuscleGroups'] as int,
            distinctSports: m['distinctSports'] as int,
            heaviestSessionVolume: (m['heaviestSessionVolume'] as num)
                .toDouble(),
            sessionsLast60Days: (m['sessionsLast60Days'] as Map)
                .cast<String, int>(),
          ),
        );
        final e = c['expected'] as Map<String, dynamic>;
        double num2(String key) => (e[key] as num).toDouble();
        expect(result.baseScore, closeTo(num2('baseScore'), 0.005));
        expect(result.achievementPoints, e['achievementPoints']);
        expect(
          result.achievementBonus,
          closeTo(num2('achievementBonus'), 0.005),
        );
        expect(result.achievementsUnlocked, e['achievementsUnlocked']);
        expect(result.totalScore, closeTo(num2('totalScore'), 0.005));
        expect(result.provisional, e['provisional']);
        expect(result.stage.label, e['stageLabel']);
      });
    }
  });

  test('18 estágios em faixas iguais', () {
    expect(stageForScore(0).label, 'Ferro 1');
    expect(stageForScore(5.6).label, 'Ferro 2');
    expect(stageForScore(16.7).label, 'Bronze 1');
    expect(stageForScore(99.99).label, 'Diamante 3');
    expect(stageForScore(100).label, 'Diamante 3');
    expect(stageForScore(100).metal, 'Diamante');
    expect(stageForScore(100).number, 3);
  });

  test('levelScore ignora respostas desconhecidas', () {
    expect(levelScore({'experience': 'lixo'}), 0);
    expect(levelScore({'experience': 'gt5y'}), 100);
    expect(levelScore(null), 0);
  });
}
