import 'package:postgres/postgres.dart';

import 'onboarding_data.dart';

/// Persistência do onboarding, sempre indexada pelo perfil da sessão.
abstract interface class OnboardingStore {
  /// Retorna o onboarding do perfil ou nulo quando ainda não foi concluído.
  Future<OnboardingData?> find(String profileId);

  /// Substitui o onboarding do perfil de forma atômica.
  Future<OnboardingData> save(String profileId, OnboardingData data);
}

/// Implementação PostgreSQL do [OnboardingStore].
class PostgresOnboardingStore implements OnboardingStore {
  PostgresOnboardingStore(this._db);
  final Connection _db;

  @override
  Future<OnboardingData> save(String profileId, OnboardingData data) async {
    await _db.runTx((tx) async {
      await tx.execute(
        Sql.named(
          'update app_profiles set age = @age, height_cm = @height, weight_kg = @weight, updated_at = now() where id = @id',
        ),
        parameters: {
          'id': profileId,
          'age': data.age,
          'height': data.heightCm,
          'weight': data.weightKg,
        },
      );
      await tx.execute(
        Sql.named(
          'insert into onboarding_profiles (profile_id, primary_goal, performance_answers) values (@id, @goal, @perf:jsonb) on conflict (profile_id) do update set primary_goal = excluded.primary_goal, performance_answers = excluded.performance_answers, completed_at = now(), updated_at = now()',
        ),
        parameters: {
          'id': profileId,
          'goal': data.goal,
          'perf': data.performance,
        },
      );
      final assessment = await tx.execute(
        Sql.named(
          'insert into health_assessments (profile_id, activity_baseline, requires_gentle_training, training_profile, consent_version, consent_accepted_at) values (@id, @baseline, @gentle, @tp, @consent, now()) on conflict (profile_id) do update set activity_baseline = excluded.activity_baseline, requires_gentle_training = excluded.requires_gentle_training, training_profile = excluded.training_profile, consent_version = excluded.consent_version, consent_accepted_at = excluded.consent_accepted_at, updated_at = now() returning id',
        ),
        parameters: {
          'id': profileId,
          'baseline': data.activityBaseline,
          'gentle': data.requiresGentleTraining,
          'tp': data.trainingProfile,
          'consent': data.consentVersion,
        },
      );
      final assessmentId = assessment.first[0];
      await tx.execute(
        Sql.named('delete from health_disclosures where assessment_id = @a'),
        parameters: {'a': assessmentId},
      );
      for (final (kind, list) in [
        ('personal', data.personal),
        ('family', data.family),
      ]) {
        for (final d in list) {
          await tx.execute(
            Sql.named(
              'insert into health_disclosures (assessment_id, disclosure_kind, question_id, status, description) values (@a, @kind, @q, @status, @desc)',
            ),
            parameters: {
              'a': assessmentId,
              'kind': kind,
              'q': d.questionId,
              'status': d.reported ? 'reported' : 'no_problem',
              'desc': d.description,
            },
          );
        }
      }
      await tx.execute(
        Sql.named('delete from physical_limitations where assessment_id = @a'),
        parameters: {'a': assessmentId},
      );
      for (final l in data.limitations) {
        await tx.execute(
          Sql.named(
            'insert into physical_limitations (assessment_id, region, limitation_type, intensity, note) values (@a, @region, @type, @intensity, @note)',
          ),
          parameters: {
            'a': assessmentId,
            'region': l.region,
            'type': l.type,
            'intensity': l.intensity,
            'note': l.note,
          },
        );
      }
      await tx.execute(
        Sql.named('delete from sport_priorities where profile_id = @id'),
        parameters: {'id': profileId},
      );
      for (var i = 0; i < data.sports.length; i++) {
        await tx.execute(
          Sql.named(
            'insert into sport_priorities (profile_id, priority, sport, weight_percent) values (@id, @p, @sport, @w)',
          ),
          parameters: {
            'id': profileId,
            'p': i + 1,
            'sport': data.sports[i],
            'w': sportWeights[i],
          },
        );
      }
    });
    return (await find(profileId))!;
  }

  @override
  Future<OnboardingData?> find(String profileId) async {
    final head = await _db.execute(
      Sql.named(
        'select g.primary_goal as goal, g.performance_answers as performance, p.age, p.height_cm::float8 as height, p.weight_kg::float8 as weight, a.id::text as assessment_id, a.activity_baseline, a.requires_gentle_training, a.training_profile, a.consent_version, a.consent_accepted_at from onboarding_profiles g join app_profiles p on p.id = g.profile_id join health_assessments a on a.profile_id = g.profile_id where g.profile_id = @id',
      ),
      parameters: {'id': profileId},
    );
    if (head.isEmpty) return null;
    final h = head.first.toColumnMap();
    final sports = await _db.execute(
      Sql.named(
        'select sport from sport_priorities where profile_id = @id order by priority',
      ),
      parameters: {'id': profileId},
    );
    final disclosures = await _db.execute(
      Sql.named(
        'select disclosure_kind, question_id, status, description from health_disclosures where assessment_id = @a order by created_at, question_id',
      ),
      parameters: {'a': h['assessment_id']},
    );
    final limitations = await _db.execute(
      Sql.named(
        'select region, limitation_type, intensity, note from physical_limitations where assessment_id = @a order by created_at, region',
      ),
      parameters: {'a': h['assessment_id']},
    );
    HealthDisclosureData map(Map<String, dynamic> r) => HealthDisclosureData(
      questionId: r['question_id'] as String,
      reported: r['status'] == 'reported',
      description: r['description'] as String?,
    );
    final rows = disclosures.map((r) => r.toColumnMap()).toList();
    final perf = h['performance'];
    return OnboardingData(
      goal: h['goal'] as String,
      age: (h['age'] as num).toInt(),
      heightCm: (h['height'] as num).toDouble(),
      weightKg: (h['weight'] as num).toDouble(),
      sports: [for (final s in sports) s[0] as String],
      activityBaseline: h['activity_baseline'] as String,
      requiresGentleTraining: h['requires_gentle_training'] as bool,
      trainingProfile: (h['training_profile'] as num).toInt(),
      personal: [
        for (final r in rows)
          if (r['disclosure_kind'] == 'personal') map(r),
      ],
      family: [
        for (final r in rows)
          if (r['disclosure_kind'] == 'family') map(r),
      ],
      limitations: [
        for (final r in limitations)
          PhysicalLimitationData(
            region: r[0] as String,
            type: r[1] as String,
            intensity: (r[2] as num).toInt(),
            note: r[3] as String?,
          ),
      ],
      consentVersion: h['consent_version'] as String,
      consentAcceptedAt: h['consent_accepted_at'] as DateTime?,
      performance: perf is Map
          ? {for (final e in perf.entries) e.key as String: e.value as String}
          : null,
    );
  }
}
