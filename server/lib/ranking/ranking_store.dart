import 'package:postgres/postgres.dart';

import 'ranking_calculator.dart';

/// Progresso público de um perfil: nunca cargas, volume, exercícios, e-mail,
/// saúde, respostas de questionário nem peso/altura/idade.
class ProgressView {
  const ProgressView({
    required this.profileId,
    required this.displayName,
    required this.username,
    required this.ranking,
    required this.weeks,
  });
  final String profileId;
  final String displayName;
  final String username;
  final RankingResult ranking;
  final List<(String weekStart, int workouts)> weeks;

  Map<String, Object?> toJson() => {
    'profileId': profileId,
    'displayName': displayName,
    'username': username,
    'totalScore': ranking.totalScore,
    'stage': ranking.stage.toJson(),
    'streakDays': ranking.metrics.currentStreak,
    'longestStreak': ranking.metrics.longestStreak,
    'totalWorkouts': ranking.metrics.totalWorkouts,
    'achievementsUnlocked': ranking.achievementsUnlocked,
    'achievementPoints': ranking.achievementPoints,
    'sports': [
      for (final c in ranking.categories)
        {'sport': c.sport, 'weightPercent': c.weightPercent},
    ],
    'weeks': [
      for (final (start, count) in weeks)
        {'weekStart': start, 'workouts': count},
    ],
  };
}

const _tz = 'America/Sao_Paulo';

/// Ranking e progresso calculados em lote por SQL agregada (6 consultas,
/// independentemente do número de perfis).
class RankingStore {
  RankingStore(this._db);
  final Connection _db;

  /// Ranking de cada perfil informado. Sessões excluídas logicamente ou
  /// futuras não contam.
  Future<Map<String, RankingResult>> rankings(List<String> profileIds) async {
    if (profileIds.isEmpty) return {};
    final params = {'ids': profileIds};
    const sessions =
        'select s.id, s.profile_id, s.category, s.performed_at, '
        "(s.performed_at at time zone '$_tz')::date as day "
        'from workout_sessions s '
        'where s.deleted_at is null and s.performed_at <= now() '
        'and s.profile_id = any(@ids:_uuid)';

    final byCategory = await _db.execute(
      Sql.named(
        'with sessions as ($sessions) '
        'select profile_id::text, category, count(*)::int, '
        "count(*) filter (where day >= (now() at time zone '$_tz')::date - 59)::int "
        'from sessions group by profile_id, category',
      ),
      parameters: params,
    );
    final streaks = await _db.execute(
      Sql.named('''
        with sessions as ($sessions),
        days as (select distinct profile_id, day from sessions),
        islands as (
          select profile_id, count(*)::int as len, max(day) as last_day
          from (
            select profile_id, day,
                   day - (row_number() over (partition by profile_id order by day))::int as grp
            from days
          ) g group by profile_id, grp
        )
        select profile_id::text, max(len)::int,
               coalesce(max(len) filter (where last_day >= (now() at time zone '$_tz')::date - 1), 0)::int
        from islands group by profile_id
      '''),
      parameters: params,
    );
    final muscles = await _db.execute(
      Sql.named(
        'with sessions as ($sessions) '
        'select s.profile_id::text, count(distinct e.muscle_group)::int '
        'from sessions s join workout_exercises e on e.workout_session_id = s.id '
        "where e.muscle_group <> '' group by s.profile_id",
      ),
      parameters: params,
    );
    final volume = await _db.execute(
      Sql.named(
        'with sessions as ($sessions) '
        'select profile_id::text, max(total)::float8 from ('
        'select s.profile_id, s.id, '
        'sum(t.repetitions * case when t.load_kg > 0 then t.load_kg else 1 end) as total '
        'from sessions s '
        'join workout_exercises e on e.workout_session_id = s.id '
        'join workout_sets t on t.workout_exercise_id = e.id '
        'group by s.profile_id, s.id) v group by profile_id',
      ),
      parameters: params,
    );
    final priorities = await _db.execute(
      Sql.named(
        'select profile_id::text, sport, weight_percent::int from sport_priorities '
        'where profile_id = any(@ids:_uuid) order by profile_id, priority',
      ),
      parameters: params,
    );
    final answers = await _db.execute(
      Sql.named(
        'select profile_id::text, performance_answers from onboarding_profiles '
        'where profile_id = any(@ids:_uuid)',
      ),
      parameters: params,
    );

    final counts = <String, Map<String, int>>{};
    final totals = <String, int>{};
    final sports = <String, int>{};
    for (final r in byCategory) {
      final id = r[0]! as String;
      totals[id] = (totals[id] ?? 0) + (r[2]! as int);
      sports[id] = (sports[id] ?? 0) + 1;
      (counts[id] ??= {})[r[1]! as String] = r[3]! as int;
    }
    final longest = {for (final r in streaks) r[0]! as String: r[1]! as int};
    final current = {for (final r in streaks) r[0]! as String: r[2]! as int};
    final muscleGroups = {
      for (final r in muscles) r[0]! as String: r[1]! as int,
    };
    final heaviest = {
      for (final r in volume) r[0]! as String: (r[1] as num).toDouble(),
    };
    final weights = <String, List<SportWeight>>{};
    for (final r in priorities) {
      (weights[r[0]! as String] ??= []).add(
        SportWeight(r[1]! as String, r[2]! as int),
      );
    }
    final performance = <String, Map<String, String>>{};
    for (final r in answers) {
      final value = r[1];
      if (value is Map) {
        performance[r[0]! as String] = {
          for (final e in value.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
        };
      }
    }

    return {
      for (final id in profileIds)
        id: computeRanking(
          sports: weights[id] ?? const [],
          performanceAnswers: performance[id],
          metrics: WorkoutMetrics(
            totalWorkouts: totals[id] ?? 0,
            longestStreak: longest[id] ?? 0,
            currentStreak: current[id] ?? 0,
            distinctMuscleGroups: muscleGroups[id] ?? 0,
            distinctSports: sports[id] ?? 0,
            heaviestSessionVolume: heaviest[id] ?? 0,
            sessionsLast60Days: counts[id] ?? const {},
          ),
        ),
    };
  }

  /// Progresso público do perfil, ou nulo se não existe.
  Future<ProgressView?> progress(String profileId) async {
    final who = await _db.execute(
      Sql.named(
        "select p.display_name, coalesce(u.username, '') from app_profiles p "
        'left join users u on u.profile_id = p.id where p.id = @p',
      ),
      parameters: {'p': profileId},
    );
    if (who.isEmpty) return null;
    final ranking = (await rankings([profileId]))[profileId]!;
    final weeks = await _db.execute(
      Sql.named('''
        with cur as (select date_trunc('week', now() at time zone '$_tz')::date as d)
        select (cur.d - w * 7)::text, count(s.id)::int
        from cur cross join generate_series(0, 7) as w
        left join workout_sessions s
          on s.profile_id = @p and s.deleted_at is null and s.performed_at <= now()
         and date_trunc('week', s.performed_at at time zone '$_tz')::date = cur.d - w * 7
        group by w, cur.d order by w desc
      '''),
      parameters: {'p': profileId},
    );
    return ProgressView(
      profileId: profileId,
      displayName: who.first[0]! as String,
      username: who.first[1]! as String,
      ranking: ranking,
      weeks: [for (final r in weeks) (r[0]! as String, r[1]! as int)],
    );
  }
}
