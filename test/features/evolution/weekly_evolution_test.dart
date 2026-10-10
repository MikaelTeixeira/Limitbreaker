import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/evolution/domain/weekly_evolution.dart';

Map<String, dynamic> w(
  String at, [
  List<List<num>> sets = const [
    [10, 0],
  ],
]) => {
  'performed_at': at,
  'exercises': [
    {
      'sets': [
        for (final s in sets) {'repetitions': s[0], 'loadKg': s[1]},
      ],
    },
  ],
};

void main() {
  // Quarta-feira 2026-10-14; semana atual começa em segunda 2026-10-12.
  final now = DateTime(2026, 10, 14, 12);

  test('lista vazia gera 8 semanas zeradas, da mais antiga à atual', () {
    final r = buildWeeklyEvolution([], now: now);
    expect(r.length, 8);
    expect(r.last.weekStart, DateTime(2026, 10, 12));
    expect(r.first.weekStart, DateTime(2026, 8, 24));
    expect(r.every((e) => e.workouts == 0 && e.volume == 0), isTrue);
    expect(r.every((e) => e.volumeChangePercent == null), isTrue);
  });

  test('domingo pertence à semana anterior; segunda abre a nova', () {
    final r = buildWeeklyEvolution([
      w('2026-10-11T23:59:00'), // domingo
      w('2026-10-12T00:00:00'), // segunda
    ], now: now);
    expect(r[6].workouts, 1);
    expect(r[7].workouts, 1);
  });

  test('treino fora das 8 semanas é ignorado', () {
    final r = buildWeeklyEvolution([
      w('2026-08-23T10:00:00'), // domingo antes da primeira semana (24/08)
      w('2026-10-19T10:00:00'), // futuro
    ], now: now);
    expect(r.fold<int>(0, (a, e) => a + e.workouts), 0);
  });

  test('base 0 gera variação nula; base positiva gera percentual', () {
    final r = buildWeeklyEvolution([
      w('2026-10-05T10:00:00', [
        [10, 10],
      ]), // 100
      w('2026-10-13T10:00:00', [
        [15, 10],
      ]), // 150
    ], now: now);
    expect(r[6].volumeChangePercent, isNull);
    expect(r[7].volumeChangePercent, closeTo(50, 1e-9));
  });

  test('performed_at inválido ou ausente é ignorado', () {
    final r = buildWeeklyEvolution([
      w('nao-e-data'),
      {'exercises': []},
    ], now: now);
    expect(r.fold<int>(0, (a, e) => a + e.workouts), 0);
  });

  test('carga 0 conta só repetições', () {
    final r = buildWeeklyEvolution([
      w('2026-10-13T10:00:00', [
        [12, 0],
        [8, 20],
      ]),
    ], now: now);
    expect(r.last.volume, 12 + 8 * 20);
  });

  test('startOfWeek devolve segunda 00:00', () {
    expect(startOfWeek(DateTime(2026, 10, 11, 23)), DateTime(2026, 10, 5));
    expect(startOfWeek(DateTime(2026, 10, 12, 8)), DateTime(2026, 10, 12));
  });
}
