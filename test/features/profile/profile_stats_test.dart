import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/profile/domain/profile_stats.dart';

Map<String, dynamic> _w(String day, String cat, [List<Map>? ex]) => {
  'performed_at': '${day}T12:00:00',
  'category': cat,
  'exercises': ex ?? const [],
};

Map<String, dynamic> _ex(String g, int reps, double kg) => {
  'name': 'x',
  'muscleGroup': g,
  'sets': [
    {'repetitions': reps, 'loadKg': kg},
  ],
};

void main() {
  final now = DateTime(2026, 10, 10, 9);

  test('sem treinos devolve vazio', () {
    final s = ProfileStats.fromWorkouts(const [], now: now);
    expect(s.totalWorkouts, 0);
    expect(s.streakDays, 0);
    expect(s.muscles, isEmpty);
  });

  test('sequência conta dias consecutivos até hoje ou ontem', () {
    final s = ProfileStats.fromWorkouts([
      _w('2026-10-10', 'strength'),
      _w('2026-10-09', 'strength'),
      _w('2026-10-08', 'running'),
      _w('2026-10-05', 'running'),
    ], now: now);
    expect(s.streakDays, 3);
    expect(s.totalWorkouts, 4);
  });

  test('sequência quebrada se último treino foi antes de ontem', () {
    final s = ProfileStats.fromWorkouts([
      _w('2026-10-07', 'strength'),
    ], now: now);
    expect(s.streakDays, 0);
  });

  test('músculos normalizam o maior volume para 100', () {
    final s = ProfileStats.fromWorkouts([
      _w('2026-10-10', 'strength', [
        _ex('Peito', 10, 40), // 400
        _ex('Costas', 10, 20), // 200
        _ex('Pernas', 10, 0), // peso corporal: 10
      ]),
    ], now: now);
    final byId = {for (final a in s.muscles) a.id: a.value};
    expect(byId['Peito'], 100);
    expect(byId['Costas'], 50);
    expect(byId['Pernas'], closeTo(2.5, 1e-9));
  });

  test('modalidades usam rótulos em português', () {
    final s = ProfileStats.fromWorkouts([
      _w('2026-10-10', 'strength'),
      _w('2026-10-09', 'strength'),
      _w('2026-10-08', 'running'),
    ], now: now);
    final byLabel = {for (final a in s.categories) a.label: a.value};
    expect(byLabel['Musculação'], 100);
    expect(byLabel['Corrida'], 50);
  });
}
