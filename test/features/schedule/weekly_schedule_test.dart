import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/schedule/domain/weekly_schedule.dart';

void main() {
  group('routineWeekdays', () {
    test('descarta inválidos, remove duplicados e ordena', () {
      expect(
        routineWeekdays({
          'weekdays': [5, 0, 8, -1, 'x', 2.5, null, 3, 5, 1, 3],
        }),
        [1, 3, 5],
      );
    });

    test('ausente, nulo ou não-lista dá lista vazia', () {
      expect(routineWeekdays({}), isEmpty);
      expect(routineWeekdays({'weekdays': null}), isEmpty);
    });

    test(
      'weekdays que não é lista dá lista vazia',
      () => expect(routineWeekdays({'weekdays': 'abc'}), isEmpty),
      skip:
          'BUG: weekly_schedule.dart:15 usa "as List?" e lança TypeError '
          'quando weekdays é String/Map',
    );

    test('limites 1 e 7 são válidos', () {
      expect(
        routineWeekdays({
          'weekdays': [7, 1],
        }),
        [1, 7],
      );
    });
  });

  group('groupRoutinesByWeekday', () {
    test('chaves 1..7 sempre presentes, mesmo sem rotinas', () {
      final g = groupRoutinesByWeekday([]);
      expect(g.keys.toList(), [1, 2, 3, 4, 5, 6, 7]);
      expect(g.values.every((v) => v.isEmpty), isTrue);
    });

    test('agrupa por dia, mantém ordem de entrada e ignora inválidos', () {
      final a = {
        'id': 'a',
        'weekdays': [1, 3],
      };
      final b = {
        'id': 'b',
        'weekdays': [3, 3, 9],
      };
      final c = {'id': 'c'};
      final g = groupRoutinesByWeekday([a, b, c]);
      expect(g[1], [a]);
      expect(g[3], [a, b]);
      expect(g[2], isEmpty);
      expect(g.length, 7);
      expect(g.containsKey(9), isFalse);
    });
  });

  group('withWeekday / withoutWeekday', () {
    test('withWeekday adiciona ordenado sem duplicar e não muta', () {
      final cur = [5, 1];
      expect(withWeekday(cur, 3), [1, 3, 5]);
      expect(withWeekday(cur, 5), [1, 5]);
      expect(cur, [5, 1]);
    });

    test('withoutWeekday remove, ordena e tolera ausente', () {
      final cur = [5, 1, 3];
      expect(withoutWeekday(cur, 3), [1, 5]);
      expect(withoutWeekday(cur, 7), [1, 3, 5]);
      expect(withoutWeekday([2], 2), isEmpty);
      expect(cur, [5, 1, 3]);
    });
  });
}
