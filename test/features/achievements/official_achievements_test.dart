import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/achievements/domain/official_achievements.dart';
import 'package:limit_breaker/features/profile/domain/profile_stats.dart';

Map<String, dynamic> workout(
  String day, {
  String category = 'strength',
  List<Map<String, dynamic>> exercises = const [],
}) => {
  'performed_at': '${day}T12:00:00',
  'category': category,
  'exercises': exercises,
};

Map<String, dynamic> exercise(String group, List<List<num>> sets) => {
  'muscleGroup': group,
  'sets': [
    for (final s in sets) {'repetitions': s[0], 'loadKg': s[1]},
  ],
};

List<Map<String, dynamic>> days(int n, {String start = '2026-01-01'}) {
  final first = DateTime.parse(start);
  return [
    for (var i = 0; i < n; i++)
      workout(
        DateTime(
          first.year,
          first.month,
          first.day + i,
        ).toIso8601String().substring(0, 10),
      ),
  ];
}

ProfileStats statsOf(int total) => ProfileStats(
  totalWorkouts: total,
  streakDays: 0,
  muscles: const [],
  categories: const [],
);

Map<String, OfficialAchievement> build(List<Map<String, dynamic>> w) => {
  for (final a in buildOfficialAchievements(w, ProfileStats.fromWorkouts(w)))
    a.id: a,
};

void main() {
  test('catálogo tem as 10 conquistas oficiais com ids estáveis', () {
    expect(build([]).keys.toList(), [
      'first_workout',
      'workouts_10',
      'workouts_50',
      'workouts_100',
      'streak_3',
      'streak_7',
      'streak_30',
      'muscle_variety_5',
      'multi_sport_3',
      'heavy_session',
    ]);
  });

  test('lista vazia: nada desbloqueado, 0 pontos, progresso zero', () {
    final all = buildOfficialAchievements([], ProfileStats.empty);
    expect(all.where((a) => a.unlocked), isEmpty);
    expect(totalOfficialPoints(all), 0);
    expect(all.every((a) => a.current == 0 && a.fraction == 0), isTrue);
  });

  group('limites exatos de total de treinos', () {
    final cases = {
      'first_workout': 1,
      'workouts_10': 10,
      'workouts_50': 50,
      'workouts_100': 100,
    };
    cases.forEach((id, target) {
      test('$id: ${target - 1} bloqueia, $target desbloqueia', () {
        List<OfficialAchievement> at(int n) =>
            buildOfficialAchievements([], statsOf(n));
        expect(at(target - 1).firstWhere((a) => a.id == id).unlocked, isFalse);
        expect(at(target).firstWhere((a) => a.id == id).unlocked, isTrue);
      });
    });
  });

  group('limites exatos de sequência', () {
    final cases = {'streak_3': 3, 'streak_7': 7, 'streak_30': 30};
    cases.forEach((id, target) {
      test('$id: ${target - 1} dias bloqueia, $target desbloqueia', () {
        expect(build(days(target - 1))[id]!.unlocked, isFalse);
        expect(build(days(target))[id]!.unlocked, isTrue);
      });
    });
  });

  group('sequência', () {
    test('usa a maior sequência histórica, não a atual', () {
      final w = [
        ...days(7, start: '2025-01-01'),
        workout('2026-03-01'),
        workout('2026-03-02'),
      ];
      expect(longestStreak(w), 7);
      expect(build(w)['streak_7']!.unlocked, isTrue);
    });

    test('dias repetidos contam uma vez e lacuna quebra a sequência', () {
      final w = [
        workout('2026-01-01'),
        workout('2026-01-01'),
        workout('2026-01-02'),
        workout('2026-01-04'),
        workout('2026-01-05'),
      ];
      expect(longestStreak(w), 2);
    });

    test('atravessa virada de mês e de ano', () {
      expect(
        longestStreak([
          workout('2025-12-30'),
          workout('2025-12-31'),
          workout('2026-01-01'),
        ]),
        3,
      );
    });

    test('lista vazia e datas inválidas dão 0', () {
      expect(longestStreak([]), 0);
      expect(
        longestStreak([
          {'performed_at': 'lixo'},
          {'performed_at': null},
          {},
        ]),
        0,
      );
    });
  });

  group('variedade muscular', () {
    List<Map<String, dynamic>> groups(List<String> g) => [
      workout('2026-01-01', exercises: [for (final x in g) exercise(x, [])]),
    ];

    test('4 grupos bloqueia, 5 desbloqueia', () {
      expect(
        build(groups(['A', 'B', 'C', 'D']))['muscle_variety_5']!.unlocked,
        isFalse,
      );
      expect(
        build(groups(['A', 'B', 'C', 'D', 'E']))['muscle_variety_5']!.unlocked,
        isTrue,
      );
    });

    test('repetidos, vazios e nulos não contam', () {
      final w = [
        workout(
          '2026-01-01',
          exercises: [
            exercise('A', []),
            exercise('A', []),
            exercise('', []),
            {'muscleGroup': null, 'sets': []},
          ],
        ),
      ];
      expect(distinctMuscleGroups(w), 1);
    });
  });

  group('multiesportivo', () {
    test('2 modalidades bloqueia, 3 desbloqueia', () {
      final two = [
        workout('2026-01-01'),
        workout('2026-01-02', category: 'running'),
      ];
      expect(build(two)['multi_sport_3']!.unlocked, isFalse);
      expect(build(two)['multi_sport_3']!.current, 2);
      final three = [...two, workout('2026-01-03', category: 'cycling')];
      expect(build(three)['multi_sport_3']!.unlocked, isTrue);
    });
  });

  group('sessão pesada', () {
    List<Map<String, dynamic>> one(List<List<num>> sets) => [
      workout('2026-01-01', exercises: [exercise('Peito', sets)]),
    ];

    test('4999 bloqueia, 5000 desbloqueia', () {
      expect(
        build(
          one([
            [49, 100],
            [99, 1],
          ]),
        )['heavy_session']!.unlocked,
        isFalse,
      );
      expect(
        build(
          one([
            [50, 100],
          ]),
        )['heavy_session']!.unlocked,
        isTrue,
      );
    });

    test('fração de volume é truncada (4999,9 não desbloqueia)', () {
      final w = one([
        [49999, 0.1],
      ]);
      expect(heaviestSessionVolume(w), closeTo(4999.9, 1e-6));
      expect(build(w)['heavy_session']!.unlocked, isFalse);
    });

    test('carga 0 conta como 1 por repetição', () {
      expect(
        heaviestSessionVolume(
          one([
            [10, 0],
            [5, 20],
          ]),
        ),
        110,
      );
      expect(
        build(
          one([
            [5000, 0],
          ]),
        )['heavy_session']!.unlocked,
        isTrue,
      );
    });

    test('não soma treinos diferentes: usa a melhor sessão', () {
      final w = [
        ...one([
          [30, 100],
        ]),
        ...one([
          [30, 100],
        ]),
      ];
      expect(heaviestSessionVolume(w), 3000);
      expect(build(w)['heavy_session']!.unlocked, isFalse);
    });
  });

  group('dados inválidos', () {
    test('sem exercícios, sem séries e campos ausentes não quebram', () {
      final w = <Map<String, dynamic>>[
        {'performed_at': '2026-01-01T10:00:00'},
        {'performed_at': 'x', 'category': 'running', 'exercises': null},
        {
          'performed_at': '2026-01-02T10:00:00',
          'exercises': [
            {'muscleGroup': 'A'},
            {'muscleGroup': 'B', 'sets': null},
            {
              'muscleGroup': 'C',
              'sets': [
                {'repetitions': null, 'loadKg': null},
                {},
              ],
            },
          ],
        },
      ];
      expect(() => build(w), returnsNormally);
      expect(heaviestSessionVolume(w), 0);
      expect(distinctMuscleGroups(w), 3);
    });
  });

  test('pontos somam só as desbloqueadas', () {
    final all = buildOfficialAchievements([], statsOf(10));
    // first_workout (5) + workouts_10 (10)
    expect(totalOfficialPoints(all), 15);
  });

  test('progresso excede o alvo mas a fração é limitada a 1', () {
    final a = buildOfficialAchievements(
      [],
      statsOf(500),
    ).firstWhere((x) => x.id == 'workouts_100');
    expect(a.current, 500);
    expect(a.fraction, 1);
    expect(a.unlocked, isTrue);
  });
}
