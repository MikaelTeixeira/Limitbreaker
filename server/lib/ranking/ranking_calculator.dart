/// Cálculo oficial do Ranking (puro, sem banco). Espelha, no servidor,
/// `QuestionnaireScoring.levelScore`, `RankingStageCatalog.forScore` e
/// `buildOfficialAchievements` do app; o servidor é a fonte única da verdade.
library;

/// Pontos de cada opção do questionário esportivo. "na" não pontua nem entra
/// na média.
const performanceLevelPoints = <String, Map<String, int>>{
  'experience': {'never': 0, 'lt6m': 1, '6m2y': 2, '2y5y': 3, 'gt5y': 4},
  'frequency': {'0_1': 0, '2': 1, '3': 2, '4': 3, '5p': 4},
  'bench_ratio': {'lt50': 1, '50_75': 2, '75_100': 3, 'gt100': 4},
  'squat_ratio': {'lt75': 1, '75_125': 2, '125_175': 3, 'gt175': 4},
  'run_pace': {'gt7': 1, '6_7': 2, '5_6': 3, 'lt5': 4},
};

/// Pontuação 0..100 do questionário (média dos pontos aplicáveis x 25).
/// Sem nenhuma resposta aplicável, 0.
double levelScore(Map<String, String>? answers) {
  if (answers == null) return 0;
  var total = 0;
  var count = 0;
  for (final question in performanceLevelPoints.entries) {
    final points = question.value[answers[question.key]];
    if (points == null) continue;
    total += points;
    count++;
  }
  return count == 0 ? 0 : total / (count * 4) * 100;
}

/// Atividade 0..100: sessões da categoria nos últimos 60 dias / 24.
double activityScore(int sessionsLast60Days) =>
    (sessionsLast60Days / 24 * 100).clamp(0, 100).toDouble();

/// Métricas de treino que alimentam conquistas e ranking.
class WorkoutMetrics {
  const WorkoutMetrics({
    this.totalWorkouts = 0,
    this.longestStreak = 0,
    this.currentStreak = 0,
    this.distinctMuscleGroups = 0,
    this.distinctSports = 0,
    this.heaviestSessionVolume = 0,
    this.sessionsLast60Days = const {},
  });

  final int totalWorkouts;
  final int longestStreak;
  final int currentStreak;
  final int distinctMuscleGroups;
  final int distinctSports;

  /// Maior volume (repetições x carga; carga 0 conta 1) de uma sessão.
  final double heaviestSessionVolume;

  /// Sessões não excluídas por categoria nos últimos 60 dias.
  final Map<String, int> sessionsLast60Days;
}

/// Conquistas oficiais (ids, limites e pontos de `official_achievements.dart`).
const _achievementCatalog = <(String, int, int)>[
  ('first_workout', 5, 1),
  ('workouts_10', 10, 10),
  ('workouts_50', 20, 50),
  ('workouts_100', 40, 100),
  ('streak_3', 5, 3),
  ('streak_7', 15, 7),
  ('streak_30', 40, 30),
  ('muscle_variety_5', 10, 5),
  ('multi_sport_3', 15, 3),
  ('heavy_session', 10, 5000),
];

/// Ids das conquistas desbloqueadas.
List<String> unlockedAchievements(WorkoutMetrics m) {
  final current = {
    'first_workout': m.totalWorkouts,
    'workouts_10': m.totalWorkouts,
    'workouts_50': m.totalWorkouts,
    'workouts_100': m.totalWorkouts,
    'streak_3': m.longestStreak,
    'streak_7': m.longestStreak,
    'streak_30': m.longestStreak,
    'muscle_variety_5': m.distinctMuscleGroups,
    'multi_sport_3': m.distinctSports,
    'heavy_session': m.heaviestSessionVolume.floor(),
  };
  return [
    for (final (id, _, target) in _achievementCatalog)
      if (current[id]! >= target) id,
  ];
}

int achievementPointsFor(List<String> unlocked) => _achievementCatalog
    .where((a) => unlocked.contains(a.$1))
    .fold(0, (sum, a) => sum + a.$2);

/// Modalidade escolhida pelo usuário com seu peso (75/15/10).
class SportWeight {
  const SportWeight(this.sport, this.weightPercent);
  final String sport;
  final int weightPercent;
}

class CategoryRanking {
  const CategoryRanking({
    required this.sport,
    required this.weightPercent,
    required this.activity,
    required this.level,
    required this.score,
  });
  final String sport;
  final int weightPercent;
  final double activity;
  final double level;
  final double score;

  Map<String, Object?> toJson() => {
    'sport': sport,
    'weightPercent': weightPercent,
    'activity': _round2(activity),
    'level': _round2(level),
    'score': _round2(score),
  };
}

class RankingStageInfo {
  const RankingStageInfo(this.label, this.metal, this.number);
  final String label;
  final String metal;
  final int number;

  Map<String, Object?> toJson() => {
    'label': label,
    'metal': metal,
    'number': number,
  };
}

const _metals = ['Ferro', 'Bronze', 'Prata', 'Ouro', 'Platina', 'Diamante'];

/// 18 estágios iguais de 0..100 (Ferro 1 .. Diamante 3).
RankingStageInfo stageForScore(double score) {
  final index = (score.clamp(0, 100) / (100 / 18)).floor().clamp(0, 17);
  final metal = _metals[index ~/ 3];
  final number = index % 3 + 1;
  return RankingStageInfo('$metal $number', metal, number);
}

class RankingResult {
  const RankingResult({
    required this.totalScore,
    required this.baseScore,
    required this.achievementPoints,
    required this.achievementBonus,
    required this.achievementsUnlocked,
    required this.provisional,
    required this.stage,
    required this.categories,
    required this.metrics,
  });
  final double totalScore;
  final double baseScore;
  final int achievementPoints;
  final double achievementBonus;
  final int achievementsUnlocked;
  final bool provisional;
  final RankingStageInfo stage;
  final List<CategoryRanking> categories;
  final WorkoutMetrics metrics;
}

double _round2(double v) => (v * 100).round() / 100;

/// Ranking 0..100. Se houver menos de 3 modalidades, os pesos são
/// renormalizados entre as existentes (ADR-017); sem nenhuma, a base é 0.
RankingResult computeRanking({
  required List<SportWeight> sports,
  required Map<String, String>? performanceAnswers,
  required WorkoutMetrics metrics,
}) {
  final level = levelScore(performanceAnswers);
  final weightSum = sports.fold(0, (sum, s) => sum + s.weightPercent);
  final categories = <CategoryRanking>[];
  var base = 0.0;
  for (final sport in sports) {
    final activity = activityScore(
      metrics.sessionsLast60Days[sport.sport] ?? 0,
    );
    final score = 0.6 * activity + 0.4 * level;
    categories.add(
      CategoryRanking(
        sport: sport.sport,
        weightPercent: sport.weightPercent,
        activity: activity,
        level: level,
        score: score,
      ),
    );
    base += sport.weightPercent / weightSum * score;
  }
  final unlocked = unlockedAchievements(metrics);
  final points = achievementPointsFor(unlocked);
  final bonus = (points * 0.1).clamp(0, 17).toDouble();
  final total = _round2((base + bonus).clamp(0, 100).toDouble());
  return RankingResult(
    totalScore: total,
    baseScore: _round2(base),
    achievementPoints: points,
    achievementBonus: _round2(bonus),
    achievementsUnlocked: unlocked.length,
    provisional: metrics.totalWorkouts == 0,
    stage: stageForScore(total),
    categories: categories,
    metrics: metrics,
  );
}
