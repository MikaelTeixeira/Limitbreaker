import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';

final workoutApiProvider = Provider<LocalApi>((ref) => LocalApi.instance);

final savedRoutinesProvider = FutureProvider<List<Map<String, dynamic>>>(
  (ref) => ref.watch(workoutApiProvider).listRoutines(),
);

final lastStrengthWorkoutProvider = FutureProvider<Map<String, dynamic>?>(
  (ref) => ref.watch(workoutApiProvider).lastStrengthWorkout(),
);
