import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/domain/profile_stats.dart';
import '../../features/ranking/domain/ranking_calculator.dart';
import '../data/local_api.dart';
import '../models/models.dart';
import 'local_demo_repository.dart';
import 'local_onboarding_repository.dart';
import 'repository_contracts.dart';

/// Provider da persistência local do onboarding.
final onboardingRepositoryProvider = Provider<OnboardingRepository>(
  (ref) => LocalOnboardingRepository(),
);

/// Provider da implementação local usada enquanto o backend evolui.
final appRepositoryProvider = Provider<LocalAppRepository>(
  (ref) => LocalAppRepository(),
);

/// Provider do contrato de treinos.
final workoutRepositoryProvider = Provider<WorkoutRepository>(
  (ref) => ref.watch(appRepositoryProvider),
);

/// Estado assíncrono que indica se o onboarding foi concluído.
final onboardingCompleteProvider = FutureProvider<bool>(
  (ref) => ref.watch(onboardingRepositoryProvider).isComplete(),
);

/// Primeiro plano disponível para a tela inicial.
final todayWorkoutProvider = FutureProvider<WorkoutPlan?>(
  (ref) => ref
      .watch(workoutRepositoryProvider)
      .getPlans()
      .then((plans) => plans.isEmpty ? null : plans.first),
);

/// Lista de planos de treino disponíveis.
final workoutPlansProvider = FutureProvider<List<WorkoutPlan>>(
  (ref) => ref.watch(workoutRepositoryProvider).getPlans(),
);

/// Lista treinos gravados na API local autenticada.
final workoutSessionsProvider = FutureProvider<List<WorkoutSession>>((
  ref,
) async {
  final items = await LocalApi.instance.listWorkouts();
  return items
      .map(
        (item) => WorkoutSession(
          id: item['id'].toString(),
          planId: item['category'].toString(),
          performedAt: DateTime.parse(item['performed_at'].toString()),
          completedAt: DateTime.parse(item['performed_at'].toString()),
          duration: Duration(
            seconds: (item['duration_seconds'] as num?)?.toInt() ?? 0,
          ),
        ),
      )
      .toList();
});

/// Detalhe de um treino persistido no histórico da pessoa autenticada.
final workoutDetailProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, workoutId) async {
      final history = await LocalApi.instance.workoutHistory(limit: 50);
      final items = (history['items'] as List? ?? const []).map(
        (item) => Map<String, dynamic>.from(item as Map),
      );
      for (final item in items) {
        if (item['id'] == workoutId) return item;
      }
      throw const LocalApiException(
        'Este treino não foi encontrado no histórico.',
        code: 'workout_not_found',
      );
    });

/// Lista atividades esportivas em memória.
final activitiesProvider = FutureProvider<List<ActivitySession>>(
  (ref) => ref.watch(appRepositoryProvider).getActivities(),
);

/// Lista recordes pessoais calculados localmente.
final personalRecordsProvider = FutureProvider<List<PersonalRecord>>(
  (ref) => ref.watch(appRepositoryProvider).getPersonalRecords(),
);

/// Nome de exibição e estatísticas reais do usuário autenticado (API local).
final myProfileProvider = FutureProvider<Map<String, dynamic>>(
  (ref) => LocalApi.instance.currentProfile(),
);

/// Estatísticas derivadas dos treinos persistidos; vazias sem sessão/API.
final profileStatsProvider = FutureProvider<ProfileStats>((ref) async {
  try {
    return ProfileStats.fromWorkouts(await LocalApi.instance.listWorkouts());
  } catch (_) {
    return ProfileStats.empty;
  }
});

/// Atributos musculares (gráfico poligonal) calculados dos treinos.
final muscleAttributesProvider = FutureProvider<List<RadarAttribute>>(
  (ref) async => (await ref.watch(profileStatsProvider.future)).muscles,
);

/// Atributos por modalidade (gráfico poligonal) calculados dos treinos.
final categoryAttributesProvider = FutureProvider<List<RadarAttribute>>(
  (ref) async => (await ref.watch(profileStatsProvider.future)).categories,
);

/// Resultado atual do ranking.
final rankingProvider = FutureProvider<RankingCalculationResult>(
  (ref) => ref.watch(appRepositoryProvider).getCurrentRanking(),
);

/// Lista amigos confirmados.
final friendsProvider = FutureProvider<List<FriendSummary>>(
  (ref) => ref.watch(appRepositoryProvider).getFriends(),
);

/// Lista convites de amizade.
final friendRequestsProvider = FutureProvider<List<FriendRequest>>(
  (ref) => ref.watch(appRepositoryProvider).getRequests(),
);

/// Lista conquistas exibidas no aplicativo.
final achievementsProvider = FutureProvider<List<Achievement>>(
  (ref) => ref.watch(appRepositoryProvider).getAchievements(),
);
