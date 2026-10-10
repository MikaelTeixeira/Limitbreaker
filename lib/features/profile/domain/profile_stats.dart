import '../../../shared/models/models.dart';

const _categoryLabels = {
  'strength': 'Musculação',
  'running': 'Corrida',
  'cycling': 'Ciclismo',
  'swimming': 'Natação',
};

/// Estatísticas do Perfil derivadas dos treinos persistidos (`GET /workouts`).
class ProfileStats {
  const ProfileStats({
    required this.totalWorkouts,
    required this.streakDays,
    required this.muscles,
    required this.categories,
  });

  final int totalWorkouts;
  final int streakDays;

  /// Volume relativo por grupo muscular (maior = 100).
  final List<RadarAttribute> muscles;

  /// Frequência relativa por modalidade (maior = 100).
  final List<RadarAttribute> categories;

  static const empty = ProfileStats(
    totalWorkouts: 0,
    streakDays: 0,
    muscles: [],
    categories: [],
  );

  /// Calcula a partir do JSON da API. [now] torna a sequência testável.
  factory ProfileStats.fromWorkouts(
    List<Map<String, dynamic>> workouts, {
    DateTime? now,
  }) {
    final today = _day((now ?? DateTime.now()).toLocal());
    final days = <DateTime>{};
    final muscleVolume = <String, double>{};
    final categoryCount = <String, int>{};

    for (final workout in workouts) {
      final performed = DateTime.tryParse('${workout['performed_at']}');
      if (performed != null) days.add(_day(performed.toLocal()));
      final category = '${workout['category']}';
      categoryCount.update(category, (v) => v + 1, ifAbsent: () => 1);
      for (final exercise in (workout['exercises'] as List? ?? const [])) {
        final map = exercise as Map;
        final group = '${map['muscleGroup']}';
        for (final set in (map['sets'] as List? ?? const [])) {
          final s = set as Map;
          final reps = (s['repetitions'] as num?)?.toDouble() ?? 0;
          final load = (s['loadKg'] as num?)?.toDouble() ?? 0;
          // Peso corporal (carga 0) conta só as repetições.
          muscleVolume.update(
            group,
            (v) => v + reps * (load > 0 ? load : 1),
            ifAbsent: () => reps * (load > 0 ? load : 1),
          );
        }
      }
    }

    var streak = 0;
    var cursor = days.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (days.contains(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    return ProfileStats(
      totalWorkouts: workouts.length,
      streakDays: streak,
      muscles: _normalize(muscleVolume, (k) => k),
      categories: _normalize({
        for (final e in categoryCount.entries) e.key: e.value.toDouble(),
      }, (k) => _categoryLabels[k] ?? k),
    );
  }
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

List<RadarAttribute> _normalize(
  Map<String, double> values,
  String Function(String) label,
) {
  final max = values.values.fold<double>(0, (a, b) => b > a ? b : a);
  if (max <= 0) return const [];
  final keys = values.keys.toList()..sort();
  return [
    for (final key in keys)
      RadarAttribute(
        id: key,
        label: label(key),
        value: values[key]! / max * 100,
      ),
  ];
}
