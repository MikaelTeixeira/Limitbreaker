import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../domain/weekly_evolution.dart';

/// Evolução semanal (8 semanas) dos treinos reais; erros chegam à tela.
final weeklyEvolutionProvider = FutureProvider.autoDispose<List<WeekEvolution>>(
  (ref) async => buildWeeklyEvolution(await LocalApi.instance.listWorkouts()),
);
