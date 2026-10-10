import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../../workouts/application/routine_providers.dart';

/// Rotinas agendadas para hoje (`GET /routines/today`); erros chegam à tela.
final todayRoutinesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(workoutApiProvider).todayRoutines(),
    );

/// Salva a agenda de uma rotina e atualiza as listas dependentes.
Future<void> saveRoutineWeekdays(
  WidgetRef ref,
  String id,
  List<int> days,
) async {
  await LocalApi.instance.setRoutineWeekdays(id, days);
  ref.invalidate(savedRoutinesProvider);
  ref.invalidate(todayRoutinesProvider);
}
