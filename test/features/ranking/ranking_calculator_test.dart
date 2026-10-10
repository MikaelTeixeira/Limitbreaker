import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/ranking/domain/ranking_calculator.dart';
import 'package:limit_breaker/shared/models/models.dart';

void main() {
  const calculator = RankingCalculator();
  const strength = ActivityCategory(id: 'strength', name: 'Força');
  const run = ActivityCategory(id: 'run', name: 'Corrida');
  const cycle = ActivityCategory(id: 'cycle', name: 'Ciclismo');
  const swim = ActivityCategory(id: 'swim', name: 'Natação');
  CategoryScore score(ActivityCategory category, double value) =>
      CategoryScore(category: category, normalizedScore: value);

  group('RankingCalculator', () {
    test('divide a escala normalizada em quinze estágios', () {
      expect(RankingStageCatalog.all, hasLength(18));
      expect(RankingStageCatalog.forScore(0).label, 'Ferro 1');
      expect(RankingStageCatalog.forScore(34).label, 'Prata 1');
      expect(RankingStageCatalog.forScore(100).label, 'Diamante 3');
    });

    test('seleciona as três maiores, ordena e aplica 75/15/10', () {
      final result = calculator.calculate([
        score(run, 70),
        score(swim, 40),
        score(strength, 90),
        score(cycle, 80),
      ], now: DateTime(2026));
      expect(result.rankedCategories.map((item) => item.category.id), [
        'strength',
        'cycle',
        'run',
      ]);
      expect(result.totalScore, closeTo(86.5, .0001));
      expect(result.appliedWeights, [.75, .15, .10]);
      expect(result.isProvisional, isFalse);
    });

    test('categorias além das três maiores não alteram o total', () {
      final topThree = calculator.calculate([
        score(strength, 90),
        score(cycle, 80),
        score(run, 70),
      ]);
      final withExtra = calculator.calculate([
        score(strength, 90),
        score(cycle, 80),
        score(run, 70),
        score(swim, 1000),
      ]);
      expect(withExtra.rankedCategories.first.category, swim);
      expect(topThree.totalScore, 86.5);
      expect(withExtra.totalScore, 96.5);
      final lowExtra = calculator.calculate([
        score(strength, 90),
        score(cycle, 80),
        score(run, 70),
        score(swim, 1),
      ]);
      expect(lowExtra.totalScore, topThree.totalScore);
    });

    test('preserva resultado decimal', () {
      final result = calculator.calculate([
        score(strength, 91.5),
        score(cycle, 82.2),
        score(run, 73.7),
      ]);
      expect(result.totalScore, closeTo(88.325, .0001));
    });

    test('uma categoria retorna provisório sem total oficial', () {
      final result = calculator.calculate([score(strength, 90)]);
      expect(
        result.status,
        RankingCalculationStatus.provisionalInsufficientCategories,
      );
      expect(result.totalScore, 90);
      expect(result.appliedWeights, [1.0]);
      expect(result.isProvisional, isTrue);
    });

    test('duas categorias renormalizam pesos 75/15 e seguem provisórias', () {
      final result = calculator.calculate([
        score(strength, 90),
        score(run, 70),
      ]);
      expect(result.appliedWeights[0], closeTo(.75 / .9, 1e-9));
      expect(result.appliedWeights[1], closeTo(.15 / .9, 1e-9));
      expect(result.totalScore, closeTo(90 * .75 / .9 + 70 * .15 / .9, 1e-9));
      expect(result.isProvisional, isTrue);
    });

    test('ausência de categorias retorna indisponível', () {
      final result = calculator.calculate(const []);
      expect(result.status, RankingCalculationStatus.unavailable);
      expect(result.rankedCategories, isEmpty);
    });

    test('limita valores normalizados à faixa de 0 a 100', () {
      final result = calculator.calculate([
        score(strength, 120),
        score(cycle, -10),
        score(run, 50),
      ]);
      expect(result.rankedCategories.map((item) => item.normalizedScore), [
        100,
        50,
        0,
      ]);
      expect(result.totalScore, 82.5);
    });
  });
}
