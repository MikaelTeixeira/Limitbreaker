/// Agregado semanal de treinos (semana de segunda a domingo, hora local).
class WeekEvolution {
  const WeekEvolution({
    required this.weekStart,
    required this.workouts,
    required this.volume,
    this.volumeChangePercent,
  });

  /// Segunda-feira 00:00 local da semana.
  final DateTime weekStart;
  final int workouts;

  /// Soma de repetições x carga (carga 0 = peso corporal conta só repetições).
  final double volume;

  /// Variação do volume vs semana anterior em %; nulo sem base (anterior = 0).
  final double? volumeChangePercent;
}

/// Primeira segunda-feira (00:00 local) da semana de [date].
DateTime startOfWeek(DateTime date) {
  final local = date.toLocal();
  return DateTime(local.year, local.month, local.day - (local.weekday - 1));
}

/// Agrega o JSON de `GET /workouts` nas últimas [weeks] semanas, da mais
/// antiga para a atual. [now] torna o cálculo testável.
List<WeekEvolution> buildWeeklyEvolution(
  List<Map<String, dynamic>> workouts, {
  DateTime? now,
  int weeks = 8,
}) {
  final current = startOfWeek(now ?? DateTime.now());
  // Uma semana a mais para calcular a variação da primeira exibida.
  final starts = [
    for (var i = weeks; i >= 0; i--)
      DateTime(current.year, current.month, current.day - 7 * i),
  ];
  final counts = List<int>.filled(starts.length, 0);
  final volumes = List<double>.filled(starts.length, 0);

  for (final workout in workouts) {
    final performed = DateTime.tryParse('${workout['performed_at']}');
    if (performed == null) continue;
    final index = starts.indexOf(startOfWeek(performed));
    if (index < 0) continue;
    counts[index]++;
    volumes[index] += _volume(workout);
  }

  return [
    for (var i = 1; i < starts.length; i++)
      WeekEvolution(
        weekStart: starts[i],
        workouts: counts[i],
        volume: volumes[i],
        volumeChangePercent: volumes[i - 1] > 0
            ? (volumes[i] - volumes[i - 1]) / volumes[i - 1] * 100
            : null,
      ),
  ];
}

double _volume(Map<String, dynamic> workout) {
  var total = 0.0;
  for (final exercise in (workout['exercises'] as List? ?? const [])) {
    for (final set in ((exercise as Map)['sets'] as List? ?? const [])) {
      final s = set as Map;
      final reps = (s['repetitions'] as num?)?.toDouble() ?? 0;
      final load = (s['loadKg'] as num?)?.toDouble() ?? 0;
      total += reps * (load > 0 ? load : 1);
    }
  }
  return total;
}
