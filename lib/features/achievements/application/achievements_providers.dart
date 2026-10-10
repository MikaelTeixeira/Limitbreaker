import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../../profile/domain/profile_stats.dart';
import '../domain/checkpoint.dart';
import '../domain/official_achievements.dart';

/// Conquistas oficiais derivadas dos treinos reais; erros chegam à tela.
final officialAchievementsProvider =
    FutureProvider.autoDispose<List<OfficialAchievement>>((ref) async {
      final workouts = await LocalApi.instance.listWorkouts();
      return buildOfficialAchievements(
        workouts,
        ProfileStats.fromWorkouts(workouts),
      );
    });

/// Pontos oficiais já conquistados.
final officialPointsProvider = FutureProvider.autoDispose<int>(
  (ref) async =>
      totalOfficialPoints(await ref.watch(officialAchievementsProvider.future)),
);

/// Quantidade de conquistas oficiais desbloqueadas.
final unlockedAchievementsCountProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.watch(
    officialAchievementsProvider.future,
  )).where((a) => a.unlocked).length,
);

/// Checkpoints pessoais do usuário (`GET /checkpoints`).
final checkpointsProvider = FutureProvider.autoDispose<List<Checkpoint>>(
  (ref) async => [
    for (final item in await LocalApi.instance.listCheckpoints())
      Checkpoint.fromJson(item),
  ],
);
