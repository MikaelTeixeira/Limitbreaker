import '../../../shared/models/models.dart';

abstract interface class CategoryScoreNormalizer {
  /// Converte a pontuação recebida para a escala oficial de 0 a 100.
  double normalize(CategoryScore score);
}

/// Normalizador provisório que apenas limita valores à faixa permitida.
class PassThroughScoreNormalizer implements CategoryScoreNormalizer {
  const PassThroughScoreNormalizer();
  @override
  double normalize(CategoryScore score) =>
      score.normalizedScore.clamp(0, 100).toDouble();
}

enum RankingCalculationStatus {
  calculated,
  provisionalInsufficientCategories,
  unavailable,
}

/// Ordem de progressão decidida pelo produto (2026-10-10).
enum RankingMetal { iron, bronze, silver, gold, platinum, diamond }

class RankingStage {
  const RankingStage({
    required this.metal,
    required this.stage,
    required this.minimumScore,
  });

  final RankingMetal metal;
  final int stage;
  final double minimumScore;

  String get metalLabel => switch (metal) {
    RankingMetal.iron => 'Ferro',
    RankingMetal.bronze => 'Bronze',
    RankingMetal.silver => 'Prata',
    RankingMetal.gold => 'Ouro',
    RankingMetal.platinum => 'Platina',
    RankingMetal.diamond => 'Diamante',
  };

  String get label => '$metalLabel $stage';
}

abstract final class RankingStageCatalog {
  static const _bandSize = 100 / 18;

  /// Encontra o estágio visual correspondente a uma pontuação.
  static RankingStage forScore(double score) {
    final index = (score.clamp(0, 100) / _bandSize).floor().clamp(0, 17);
    return RankingStage(
      metal: RankingMetal.values[index ~/ 3],
      stage: (index % 3) + 1,
      minimumScore: index * _bandSize,
    );
  }

  static List<RankingStage> get all => List.generate(
    18,
    (index) => RankingStage(
      metal: RankingMetal.values[index ~/ 3],
      stage: (index % 3) + 1,
      minimumScore: index * _bandSize,
    ),
  );
}

class RankingCalculationResult {
  const RankingCalculationResult({
    required this.totalScore,
    required this.rankedCategories,
    required this.appliedWeights,
    required this.isProvisional,
    required this.status,
    required this.calculatedAt,
  });
  final double? totalScore;
  final List<CategoryScore> rankedCategories;
  final List<double> appliedWeights;
  final bool isProvisional;
  final RankingCalculationStatus status;
  final DateTime calculatedAt;
}

class RankingCalculator {
  const RankingCalculator({
    this.normalizer = const PassThroughScoreNormalizer(),
  });
  static const weights = <double>[.75, .15, .10];
  final CategoryScoreNormalizer normalizer;

  /// Calcula o ranking usando apenas as três maiores categorias normalizadas.
  RankingCalculationResult calculate(
    List<CategoryScore> scores, {
    DateTime? now,
  }) {
    final calculatedAt = now ?? DateTime.now();
    if (scores.isEmpty) {
      return RankingCalculationResult(
        totalScore: null,
        rankedCategories: const [],
        appliedWeights: const [],
        isProvisional: true,
        status: RankingCalculationStatus.unavailable,
        calculatedAt: calculatedAt,
      );
    }
    final sorted =
        scores
            .map(
              (item) => CategoryScore(
                category: item.category,
                normalizedScore: normalizer.normalize(item),
              ),
            )
            .toList()
          ..sort((a, b) => b.normalizedScore.compareTo(a.normalizedScore));
    final top = sorted.take(3).toList(growable: false);
    if (top.length < 3) {
      // Decisão do produto (2026-10-10): renormalizar os pesos restantes.
      final used = weights.take(top.length).toList(growable: false);
      final sum = used.reduce((a, b) => a + b);
      final renormalized = [for (final w in used) w / sum];
      final partial = List.generate(
        top.length,
        (index) => top[index].normalizedScore * renormalized[index],
      ).reduce((a, b) => a + b);
      return RankingCalculationResult(
        totalScore: partial,
        rankedCategories: top,
        appliedWeights: renormalized,
        isProvisional: true,
        status: RankingCalculationStatus.provisionalInsufficientCategories,
        calculatedAt: calculatedAt,
      );
    }
    final total = List.generate(
      3,
      (index) => top[index].normalizedScore * weights[index],
    ).reduce((a, b) => a + b);
    return RankingCalculationResult(
      totalScore: total,
      rankedCategories: top,
      appliedWeights: weights,
      isProvisional: false,
      status: RankingCalculationStatus.calculated,
      calculatedAt: calculatedAt,
    );
  }
}
