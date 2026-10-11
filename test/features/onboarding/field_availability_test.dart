import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/onboarding/domain/field_availability.dart';

void main() {
  test('validates locally before checking availability', () {
    expect(availabilityDebounce, const Duration(milliseconds: 500));
    expect(shouldCheckAvailability(AvailabilityField.email, ' bad '), false);
    expect(
      shouldCheckAvailability(AvailabilityField.email, ' QA@Example.test '),
      true,
    );
    expect(shouldCheckAvailability(AvailabilityField.username, 'ab'), false);
    expect(shouldCheckAvailability(AvailabilityField.username, 'a b'), true);
    expect(
      shouldCheckAvailability(AvailabilityField.username, 'a' * 31),
      false,
    );
    expect(shouldCheckAvailability(AvailabilityField.username, 'abc'), true);
  });

  test('parses only a boolean in the requested field', () {
    expect(
      parseAvailability({
        'email': {'available': true},
      }, AvailabilityField.email),
      AvailabilityStatus.available,
    );
    expect(
      parseAvailability({
        'username': {'available': false},
      }, AvailabilityField.username),
      AvailabilityStatus.taken,
    );
    for (final body in <Map<String, dynamic>>[
      {},
      {
        'email': {'available': 'true'},
      },
      {
        'username': {'available': false},
      },
    ]) {
      expect(
        parseAvailability(body, AvailabilityField.email),
        AvailabilityStatus.unknown,
      );
    }
  });

  test('messages are neutral while idle or after failure', () {
    expect(
      availabilityMessage(AvailabilityField.email, AvailabilityStatus.idle),
      isNull,
    );
    expect(
      availabilityMessage(
        AvailabilityField.username,
        AvailabilityStatus.unknown,
      ),
      isNull,
    );
    expect(
      availabilityMessage(AvailabilityField.email, AvailabilityStatus.checking),
      'Verificando...',
    );
    expect(
      availabilityMessage(
        AvailabilityField.email,
        AvailabilityStatus.available,
      ),
      'E-mail disponível.',
    );
    expect(
      availabilityMessage(AvailabilityField.username, AvailabilityStatus.taken),
      contains('já está em uso'),
    );
  });

  test('debounces typing and discards an obsolete response', () async {
    final first = Completer<AvailabilityStatus>();
    final calls = <String>[];
    final states = <AvailabilityStatus>[];
    final checker = AvailabilityChecker(
      field: AvailabilityField.username,
      fetch: (value) {
        calls.add(value);
        return value == 'first'
            ? first.future
            : Future.value(AvailabilityStatus.available);
      },
      onChanged: states.add,
      debounce: const Duration(milliseconds: 20),
    );
    addTearDown(checker.dispose);
    checker.textChanged('fir');
    checker.textChanged('first');
    await Future<void>.delayed(const Duration(milliseconds: 35));
    expect(calls, ['first']);
    expect(checker.status, AvailabilityStatus.checking);
    checker.textChanged('second');
    await Future<void>.delayed(const Duration(milliseconds: 35));
    expect(calls, ['first', 'second']);
    expect(checker.status, AvailabilityStatus.available);
    first.complete(AvailabilityStatus.taken);
    await Future<void>.delayed(Duration.zero);
    expect(checker.status, AvailabilityStatus.available);
    expect(states.last, AvailabilityStatus.available);
  });

  test('blur checks immediately and failures become unknown', () async {
    final calls = <String>[];
    final checker = AvailabilityChecker(
      field: AvailabilityField.email,
      fetch: (value) async {
        calls.add(value);
        throw StateError('simulated failure');
      },
      onChanged: (_) {},
      debounce: const Duration(seconds: 1),
    );
    addTearDown(checker.dispose);
    checker.textChanged('a@example.test');
    checker.blurred('a@example.test');
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['a@example.test']);
    expect(checker.status, AvailabilityStatus.unknown);
  });
}
