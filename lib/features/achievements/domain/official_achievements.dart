import '../../profile/domain/profile_stats.dart';

/// Conquista oficial do app com o estado derivado dos treinos.
class OfficialAchievement {
  const OfficialAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.points,
    required this.current,
    required this.target,
  });

  /// Identificador estável do catálogo.
  final String id;
  final String title;
  final String description;
  final int points;

  /// Progresso atual (pode exceder [target]).
  final int current;
  final int target;

  bool get unlocked => current >= target;

  /// Fração 0..1 para barras de progresso.
  double get fraction => target <= 0 ? 0 : (current / target).clamp(0.0, 1.0);
}

/// Total de pontos das conquistas desbloqueadas.
int totalOfficialPoints(List<OfficialAchievement> items) =>
    items.where((a) => a.unlocked).fold(0, (sum, a) => sum + a.points);

/// Maior sequência histórica de dias consecutivos com treino (hora local).
int longestStreak(List<Map<String, dynamic>> workouts) {
  final days = <DateTime>{};
  for (final workout in workouts) {
    final performed = DateTime.tryParse('${workout['performed_at']}');
    if (performed == null) continue;
    final local = performed.toLocal();
    days.add(DateTime(local.year, local.month, local.day));
  }
  var best = 0;
  for (final day in days) {
    final previous = DateTime(day.year, day.month, day.day - 1);
    if (days.contains(previous)) continue; // só conta a partir do início
    var length = 1;
    var cursor = DateTime(day.year, day.month, day.day + 1);
    while (days.contains(cursor)) {
      length++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    if (length > best) best = length;
  }
  return best;
}

/// Maior volume (repetições x carga) de uma única sessão; carga 0 conta 1.
double heaviestSessionVolume(List<Map<String, dynamic>> workouts) {
  var best = 0.0;
  for (final workout in workouts) {
    var total = 0.0;
    for (final exercise in (workout['exercises'] as List? ?? const [])) {
      for (final set in ((exercise as Map)['sets'] as List? ?? const [])) {
        final s = set as Map;
        final reps = (s['repetitions'] as num?)?.toDouble() ?? 0;
        final load = (s['loadKg'] as num?)?.toDouble() ?? 0;
        total += reps * (load > 0 ? load : 1);
      }
    }
    if (total > best) best = total;
  }
  return best;
}

/// Quantidade de grupos musculares distintos treinados.
int distinctMuscleGroups(List<Map<String, dynamic>> workouts) {
  final groups = <String>{};
  for (final workout in workouts) {
    for (final exercise in (workout['exercises'] as List? ?? const [])) {
      final group = (exercise as Map)['muscleGroup'];
      if (group != null && '$group'.isNotEmpty) groups.add('$group');
    }
  }
  return groups.length;
}

/// Catálogo oficial com o estado de cada conquista. Puro e testável.
List<OfficialAchievement> buildOfficialAchievements(
  List<Map<String, dynamic>> workouts,
  ProfileStats stats,
) {
  final total = stats.totalWorkouts;
  final streak = longestStreak(workouts);
  final muscles = distinctMuscleGroups(workouts);
  final sports = {for (final w in workouts) '${w['category']}'}.length;
  final heavy = heaviestSessionVolume(workouts).floor();

  OfficialAchievement a(
    String id,
    String title,
    String description,
    int points,
    int current,
    int target,
  ) => OfficialAchievement(
    id: id,
    title: title,
    description: description,
    points: points,
    current: current,
    target: target,
  );

  return [
    a('first_workout', 'Primeiro treino', 'Registre 1 treino.', 5, total, 1),
    a('workouts_10', '10 treinos', 'Registre 10 treinos.', 10, total, 10),
    a('workouts_50', '50 treinos', 'Registre 50 treinos.', 20, total, 50),
    a('workouts_100', '100 treinos', 'Registre 100 treinos.', 40, total, 100),
    a(
      'streak_3',
      'Sequência de 3 dias',
      'Treine 3 dias seguidos.',
      5,
      streak,
      3,
    ),
    a(
      'streak_7',
      'Sequência de 7 dias',
      'Treine 7 dias seguidos.',
      15,
      streak,
      7,
    ),
    a(
      'streak_30',
      'Sequência de 30 dias',
      'Treine 30 dias seguidos.',
      40,
      streak,
      30,
    ),
    a(
      'muscle_variety_5',
      'Corpo completo',
      'Treine 5 grupos musculares diferentes.',
      10,
      muscles,
      5,
    ),
    a(
      'multi_sport_3',
      'Multiesportivo',
      'Registre 3 modalidades diferentes.',
      15,
      sports,
      3,
    ),
    a(
      'heavy_session',
      'Sessão pesada',
      'Alcance 5000 de volume (repetições x carga) em um treino.',
      10,
      heavy,
      5000,
    ),
  ];
}
