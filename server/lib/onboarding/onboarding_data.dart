/// Objetivos aceitos no onboarding (espelha `UserGoal` do app).
const onboardingGoals = {
  'gain_muscle',
  'lose_fat',
  'conditioning',
  'sports_performance',
  'health',
  'maintain_fitness',
};

/// Modalidades aceitas no onboarding (espelha `SportType` do app).
const onboardingSports = {
  'strength',
  'running',
  'cycling',
  'swimming',
  'football',
  'martial_arts',
};

/// Peso do Ranking por prioridade: primária 75%, secundária 15%, terciária 10%.
const sportWeights = [75, 15, 10];

/// Declaração de saúde pessoal ou familiar. Nunca deve ir para logs.
class HealthDisclosureData {
  const HealthDisclosureData({
    required this.questionId,
    required this.reported,
    this.description,
  });

  final String questionId;
  final bool reported;
  final String? description;

  Map<String, Object?> toJson() => {
    'questionId': questionId,
    'status': reported ? 'reported' : 'no_problem',
    'description': description,
  };
}

/// Limitação física relatada. Dado de saúde: nunca em log.
class PhysicalLimitationData {
  const PhysicalLimitationData({
    required this.region,
    required this.type,
    required this.intensity,
    this.note,
  });

  final String region;
  final String type;
  final int intensity;
  final String? note;

  Map<String, Object?> toJson() => {
    'region': region,
    'type': type,
    'intensity': intensity,
    'note': note,
  };
}

/// Onboarding completo de uma pessoa, já validado.
class OnboardingData {
  const OnboardingData({
    required this.goal,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.sports,
    required this.activityBaseline,
    required this.requiresGentleTraining,
    required this.trainingProfile,
    required this.personal,
    required this.family,
    this.limitations = const [],
    required this.consentVersion,
    this.consentAcceptedAt,
  });

  final String goal;
  final int age;
  final double heightCm;
  final double weightKg;

  /// Modalidades em ordem de prioridade (primária primeiro).
  final List<String> sports;
  final String activityBaseline;
  final bool requiresGentleTraining;

  /// Perfil de treino de 1 a 4.
  final int trainingProfile;
  final List<HealthDisclosureData> personal;
  final List<HealthDisclosureData> family;
  final List<PhysicalLimitationData> limitations;
  final String consentVersion;

  /// Preenchido pelo servidor ao gravar; ignorado se vier do cliente.
  final DateTime? consentAcceptedAt;

  String get primarySport => sports.first;

  Map<String, Object?> toJson() => {
    'goal': goal,
    'profile': {'age': age, 'heightCm': heightCm, 'weightKg': weightKg},
    'sports': [
      for (var i = 0; i < sports.length; i++)
        {
          'sport': sports[i],
          'priority': i + 1,
          'weightPercent': sportWeights[i],
        },
    ],
    'health': {
      'activityBaseline': activityBaseline,
      'requiresGentleTraining': requiresGentleTraining,
      'trainingProfile': trainingProfile,
      'personal': [for (final d in personal) d.toJson()],
      'family': [for (final d in family) d.toJson()],
      'limitations': [for (final l in limitations) l.toJson()],
    },
    'consent': {
      'accepted': true,
      'version': consentVersion,
      'acceptedAt': consentAcceptedAt?.toUtc().toIso8601String(),
    },
  };
}
