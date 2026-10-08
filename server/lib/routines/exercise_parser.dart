import 'routine_store.dart';

String? _text(Object? value, int min, int max) {
  final text = value is String ? value.trim() : '';
  return text.length >= min && text.length <= max ? text : null;
}

int? _lenientInt(Object? value, int min, int max) {
  final number = value is num ? value.toInt() : int.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

double? _lenientNumber(Object? value, double min, double max) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

/// Valida uma lista de exercícios e acumula erros em [errors] por campo.
///
/// Cada exercício traz `sets:[{repetitions,loadKg}]`. Com [acceptUniform], o
/// formato antigo (`sets` inteiro + `repetitions` + `loadKg`) também é aceito
/// e expandido em séries idênticas. Retorna nulo se houver erro.
List<RoutineExercise>? parseExercises(
  Object? value,
  Map<String, String> errors, {
  required int maxSets,
  int maxExercises = 50,
  int minExercises = 1,
  bool acceptUniform = false,
}) {
  if (value is! List ||
      value.length < minExercises ||
      value.length > maxExercises) {
    errors['exercises'] =
        'Informe de $minExercises a $maxExercises exercícios.';
    return null;
  }
  final before = errors.length;
  final result = <RoutineExercise>[];
  for (var i = 0; i < value.length; i++) {
    final raw = value[i];
    final key = 'exercises[$i]';
    if (raw is! Map) {
      errors[key] = 'Exercício inválido.';
      continue;
    }
    final name = _text(raw['name'], 2, 100);
    final group = _text(raw['muscleGroup'], 2, 50);
    if (name == null) errors['$key.name'] = 'Use de 2 a 100 caracteres.';
    if (group == null) errors['$key.muscleGroup'] = 'Use de 2 a 50 caracteres.';
    final rawSets = raw['sets'];
    final sets = <RoutineSet>[];
    if (rawSets is List) {
      if (rawSets.isEmpty || rawSets.length > maxSets) {
        errors['$key.sets'] = 'Informe de 1 a $maxSets séries.';
      }
      for (var j = 0; j < rawSets.length && j < maxSets; j++) {
        final s = rawSets[j];
        final reps = s is Map && s['repetitions'] is int
            ? s['repetitions'] as int
            : null;
        final load = s is Map && s['loadKg'] is num
            ? (s['loadKg'] as num).toDouble()
            : null;
        if (reps == null || reps < 1 || reps > 1000) {
          errors['$key.sets[$j].repetitions'] = 'Use de 1 a 1000.';
        } else if (load == null || load < 0 || load > 2000) {
          errors['$key.sets[$j].loadKg'] = 'Use de 0 a 2000.';
        } else {
          sets.add(RoutineSet(repetitions: reps, loadKg: load));
        }
      }
    } else if (acceptUniform) {
      final count = _lenientInt(rawSets, 1, maxSets);
      final reps = _lenientInt(raw['repetitions'], 1, 1000);
      final load = _lenientNumber(raw['loadKg'], 0, 2000);
      if (count == null) errors['$key.sets'] = 'Use de 1 a $maxSets.';
      if (reps == null) errors['$key.repetitions'] = 'Use de 1 a 1000.';
      if (load == null) errors['$key.loadKg'] = 'Use de 0 a 2000.';
      if (count != null && reps != null && load != null) {
        sets.addAll([
          for (var j = 0; j < count; j++)
            RoutineSet(repetitions: reps, loadKg: load),
        ]);
      }
    } else {
      errors['$key.sets'] = 'Informe de 1 a $maxSets séries.';
    }
    if (name != null && group != null) {
      result.add(RoutineExercise(name: name, muscleGroup: group, sets: sets));
    }
  }
  return errors.length == before ? result : null;
}
