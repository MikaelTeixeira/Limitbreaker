import '../../../shared/models/models.dart';
import '../domain/training_profile_calculator.dart';

/// Converte os modelos do app no contrato de gravação do servidor.
class OnboardingSubmission {
  const OnboardingSubmission({
    required this.goal,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.sports,
    required this.personal,
    required this.family,
    required this.activityBaseline,
    required this.requiresGentleTraining,
    required this.limitations,
    required this.consentVersion,
    this.performance = const {},
  });

  final UserGoal goal;
  final int age;
  final double heightCm;
  final double weightKg;
  final List<SportType> sports;
  final List<HealthDisclosure> personal;
  final List<HealthDisclosure> family;
  final ActivityBaseline activityBaseline;
  final bool requiresGentleTraining;
  final List<PhysicalLimitation> limitations;
  final String consentVersion;

  /// Respostas do questionário esportivo (perguntaId -> opçãoId).
  final Map<String, String> performance;

  Map<String, Object?> toJson() {
    final profile = const TrainingProfileCalculator().calculate(
      personalDisclosures: personal,
      familyHistory: family,
      activityBaseline: activityBaseline,
      requiresGentleTraining: requiresGentleTraining,
    );
    return {
      'goal': switch (goal) {
        UserGoal.gainMuscle => 'gain_muscle',
        UserGoal.loseFat => 'lose_fat',
        UserGoal.conditioning => 'conditioning',
        UserGoal.sportsPerformance => 'sports_performance',
        UserGoal.health => 'health',
        UserGoal.maintainFitness => 'maintain_fitness',
      },
      'profile': {'age': age, 'heightCm': heightCm, 'weightKg': weightKg},
      'sports': [
        for (final sport in sports)
          switch (sport) {
            SportType.strength => 'strength',
            SportType.running => 'running',
            SportType.cycling => 'cycling',
            SportType.swimming => 'swimming',
            SportType.football => 'football',
            SportType.martialArts => 'martial_arts',
          },
      ],
      'health': {
        'activityBaseline': activityBaseline == ActivityBaseline.active
            ? 'active'
            : 'sedentary',
        'requiresGentleTraining': requiresGentleTraining,
        'trainingProfile': profile.index + 1,
        'personal': [for (final item in personal) _disclosure(item)],
        'family': [for (final item in family) _disclosure(item)],
        'limitations': [
          for (final item in limitations)
            {
              'region': item.region,
              'type': item.type,
              'intensity': item.intensity,
              if (item.note != null) 'note': item.note,
            },
        ],
      },
      if (performance.isNotEmpty) 'performance': performance,
      'consent': {'accepted': true, 'version': consentVersion},
    };
  }

  static Map<String, Object?> _disclosure(HealthDisclosure item) => {
    'questionId': item.questionId,
    'status': item.status == DisclosureStatus.reported
        ? 'reported'
        : 'no_problem',
    if (item.isReported) 'description': item.description,
  };
}
