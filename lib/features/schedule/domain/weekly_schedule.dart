/// Rótulos dos dias da semana (índice 0 = segunda = weekday 1).
const weekdayLabels = [
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo',
];

/// Dias agendados de uma rotina (JSON da API), válidos e ordenados.
List<int> routineWeekdays(Map<String, dynamic> routine) {
  final days = <int>{
    for (final d in (routine['weekdays'] as List? ?? const []))
      if (d is int && d >= 1 && d <= 7) d,
  };
  return days.toList()..sort();
}

/// Agrupa as rotinas por dia: chaves 1..7, sempre presentes.
Map<int, List<Map<String, dynamic>>> groupRoutinesByWeekday(
  List<Map<String, dynamic>> routines,
) {
  final result = <int, List<Map<String, dynamic>>>{
    for (var d = 1; d <= 7; d++) d: [],
  };
  for (final routine in routines) {
    for (final day in routineWeekdays(routine)) {
      result[day]!.add(routine);
    }
  }
  return result;
}

/// Conjunto de dias após adicionar [weekday]; sem duplicar.
List<int> withWeekday(List<int> current, int weekday) =>
    ({...current, weekday}.toList()..sort());

/// Conjunto de dias após remover [weekday].
List<int> withoutWeekday(List<int> current, int weekday) =>
    (current.where((d) => d != weekday).toList()..sort());
