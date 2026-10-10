import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/onboarding/application/onboarding_submission.dart';
import 'package:limit_breaker/shared/models/models.dart';

void main() {
  const base = OnboardingSubmission(
    goal: UserGoal.sportsPerformance,
    age: 29,
    heightCm: 171.5,
    weightKg: 70.2,
    sports: [SportType.running, SportType.strength, SportType.swimming],
    personal: [
      HealthDisclosure(
        questionId: 'general_health',
        status: DisclosureStatus.noProblem,
      ),
    ],
    family: [
      HealthDisclosure(
        questionId: 'family_history',
        status: DisclosureStatus.reported,
        description: 'Descricao sintetica',
      ),
    ],
    activityBaseline: ActivityBaseline.sedentary,
    requiresGentleTraining: false,
    limitations: [],
    consentVersion: '0.1',
  );

  test('mapeia goal, profile, sports ordenados, health e consent', () {
    final json = base.toJson();

    expect(json['goal'], 'sports_performance');
    expect(json['profile'], {'age': 29, 'heightCm': 171.5, 'weightKg': 70.2});
    expect(json['sports'], ['running', 'strength', 'swimming']);
    expect(json['health'], {
      'activityBaseline': 'sedentary',
      'requiresGentleTraining': false,
      'trainingProfile': 3,
      'personal': [
        {'questionId': 'general_health', 'status': 'no_problem'},
      ],
      'family': [
        {
          'questionId': 'family_history',
          'status': 'reported',
          'description': 'Descricao sintetica',
        },
      ],
      'limitations': <Object>[],
    });
    expect(json['consent'], {'accepted': true, 'version': '0.1'});
  });

  test('mapeia todos os objetivos para o contrato', () {
    const expected = {
      UserGoal.gainMuscle: 'gain_muscle',
      UserGoal.loseFat: 'lose_fat',
      UserGoal.conditioning: 'conditioning',
      UserGoal.sportsPerformance: 'sports_performance',
      UserGoal.health: 'health',
      UserGoal.maintainFitness: 'maintain_fitness',
    };

    for (final entry in expected.entries) {
      final json = OnboardingSubmission(
        goal: entry.key,
        age: base.age,
        heightCm: base.heightCm,
        weightKg: base.weightKg,
        sports: base.sports,
        personal: base.personal,
        family: base.family,
        activityBaseline: base.activityBaseline,
        requiresGentleTraining: base.requiresGentleTraining,
        limitations: base.limitations,
        consentVersion: base.consentVersion,
      ).toJson();
      expect(json['goal'], entry.value);
    }
  });

  test('perfil 4 exige requiresGentleTraining no contrato', () {
    const submission = OnboardingSubmission(
      goal: UserGoal.health,
      age: 29,
      heightCm: 171.5,
      weightKg: 70.2,
      sports: [SportType.martialArts, SportType.cycling, SportType.football],
      personal: [],
      family: [],
      activityBaseline: ActivityBaseline.active,
      requiresGentleTraining: true,
      limitations: [
        PhysicalLimitation(
          region: 'regiao_teste',
          type: 'tipo_teste',
          intensity: 2,
        ),
      ],
      consentVersion: '0.1',
    );

    final json = submission.toJson();
    expect(json['goal'], 'health');
    expect(json['sports'], ['martial_arts', 'cycling', 'football']);
    expect(json['health'], containsPair('requiresGentleTraining', true));
    expect(json['health'], containsPair('trainingProfile', 4));
    expect((json['health'] as Map)['limitations'], [
      {'region': 'regiao_teste', 'type': 'tipo_teste', 'intensity': 2},
    ]);
  });

  test('performance vazio não gera a chave; preenchido gera', () {
    expect(base.toJson().containsKey('performance'), isFalse);

    final json = OnboardingSubmission(
      goal: base.goal,
      age: base.age,
      heightCm: base.heightCm,
      weightKg: base.weightKg,
      sports: base.sports,
      personal: base.personal,
      family: base.family,
      activityBaseline: base.activityBaseline,
      requiresGentleTraining: base.requiresGentleTraining,
      limitations: base.limitations,
      consentVersion: base.consentVersion,
      performance: const {'experience': 'lt6m', 'run_pace': 'na'},
    ).toJson();
    expect(json['performance'], {'experience': 'lt6m', 'run_pace': 'na'});
  });
}
