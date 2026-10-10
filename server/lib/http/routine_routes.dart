import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../routines/exercise_parser.dart';
import '../routines/routine_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const _maxBodyBytes = 64 * 1024;
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
const _categories = {'strength', 'running', 'cycling', 'swimming'};

/// Endpoints `/routines` e `/workouts/last`. A identidade vem somente do token.
class RoutineRoutes {
  RoutineRoutes({
    required this.resolveProfile,
    required this.store,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final ProfileResolver resolveProfile;
  final RoutineStore store;
  final DateTime Function() _now;

  /// Rotinas agendadas para hoje. `?weekday=1..7` (1 = segunda) substitui o
  /// dia; o padrão é o dia atual em America/Sao_Paulo (UTC-3 fixo, sem horário
  /// de verão desde 2019), independente do fuso do servidor.
  Future<Response> today(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final raw = request.url.queryParameters['weekday'];
    final weekday = raw == null
        ? _now().toUtc().subtract(const Duration(hours: 3)).weekday
        : int.tryParse(raw);
    if (weekday == null || weekday < 1 || weekday > 7) {
      return _invalid({'weekday': 'Use um inteiro de 1 a 7.'});
    }
    final items = await store.today(profileId, weekday);
    return _json({
      'weekday': weekday,
      'items': [for (final r in items) r.toJson()],
    });
  });

  Future<Response> list(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final items = await store.list(profileId);
    return _json({
      'items': [for (final r in items) r.toJson()],
    });
  });

  Future<Response> create(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final (body, failure) = await _readBody(request);
    if (body == null) return failure!;
    final errors = <String, String>{};
    final name = _name(body['name'], errors);
    final exercises = parseExercises(
      body['exercises'],
      errors,
      maxSets: maxSetsPerExercise,
    );
    final weekdays = body.containsKey('weekdays')
        ? _weekdays(body['weekdays'], errors)
        : const <int>[];
    if (errors.isNotEmpty) return _invalid(errors);
    return _save(profileId, name!, exercises!, weekdays!);
  });

  Future<Response> fromWorkout(Request request, String sessionId) =>
      _guard(() async {
        final profileId = await resolveProfile(request);
        if (profileId == null) return _unauthorized();
        final (body, failure) = await _readBody(request);
        if (body == null) return failure!;
        final errors = <String, String>{};
        final name = _name(body['name'], errors);
        if (errors.isNotEmpty) return _invalid(errors);
        final exercises = _uuid.hasMatch(sessionId)
            ? await store.workoutExercises(profileId, sessionId)
            : null;
        if (exercises == null) {
          return apiError(404, 'workout_not_found', 'Treino não encontrado.');
        }
        if (exercises.isEmpty) {
          return _invalid({'sessionId': 'O treino não tem exercícios.'});
        }
        return _save(profileId, name!, exercises, const []);
      });

  Future<Response> delete(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final removed = _uuid.hasMatch(id) && await store.delete(profileId, id);
    return removed
        ? Response(204, headers: apiHeaders)
        : apiError(404, 'routine_not_found', 'Rotina não encontrada.');
  });

  Future<Response> rename(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final (body, failure) = await _readBody(request);
    if (body == null) return failure!;
    final errors = <String, String>{};
    final hasName = body.containsKey('name');
    final hasWeekdays = body.containsKey('weekdays');
    if (!hasName && !hasWeekdays) {
      errors['body'] = 'Informe name e/ou weekdays.';
    }
    final name = hasName ? _name(body['name'], errors) : null;
    final weekdays = hasWeekdays ? _weekdays(body['weekdays'], errors) : null;
    if (errors.isNotEmpty) return _invalid(errors);
    try {
      final routine = _uuid.hasMatch(id)
          ? await store.update(profileId, id, name: name, weekdays: weekdays)
          : null;
      return routine == null
          ? apiError(404, 'routine_not_found', 'Rotina não encontrada.')
          : _json(routine.toJson());
    } on RoutineNameTaken {
      return _nameTaken();
    }
  });

  Future<Response> restore(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    try {
      final routine = _uuid.hasMatch(id)
          ? await store.restore(profileId, id)
          : null;
      return routine == null
          ? apiError(404, 'routine_not_found', 'Rotina não encontrada.')
          : _json(routine.toJson());
    } on RoutineNameTaken {
      return _nameTaken();
    } on RoutineLimitReached {
      return _limit();
    }
  });

  Future<Response> lastWorkout(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final category = request.url.queryParameters['category'] ?? 'strength';
    if (!_categories.contains(category)) {
      return _invalid({'category': 'Categoria inválida.'});
    }
    final workout = await store.lastWorkout(profileId, category);
    return workout == null
        ? apiError(404, 'workout_not_found', 'Nenhum treino encontrado.')
        : _json(workout.toJson());
  });

  Future<Response> _save(
    String profileId,
    String name,
    List<RoutineExercise> exercises,
    List<int> weekdays,
  ) async {
    try {
      final routine = await store.create(
        profileId,
        name,
        exercises,
        weekdays: weekdays,
      );
      return Response(
        201,
        body: jsonEncode(routine.toJson()),
        headers: apiHeaders,
      );
    } on RoutineNameTaken {
      return _nameTaken();
    } on RoutineLimitReached {
      return _limit();
    }
  }

  /// Retorna o corpo JSON ou a resposta de erro correspondente.
  Future<(Map<String, dynamic>?, Response?)> _readBody(Request request) async {
    final raw = await request.readAsString();
    if (raw.length > _maxBodyBytes) {
      return (
        null,
        apiError(
          413,
          'payload_too_large',
          'Corpo da requisição grande demais.',
        ),
      );
    }
    try {
      final body = jsonDecode(raw);
      if (body is Map<String, dynamic>) return (body, null);
    } on FormatException {
      // cai no erro padronizado abaixo
    }
    return (null, apiError(400, 'invalid_json', 'JSON inválido.'));
  }

  Future<Response> _guard(Future<Response> Function() action) async {
    try {
      return await action();
    } catch (_) {
      return apiError(
        500,
        'internal_error',
        'Não foi possível concluir a operação.',
      );
    }
  }
}

String? _name(Object? value, Map<String, String> errors) {
  final text = value is String ? value.trim() : '';
  if (text.length < 2 || text.length > 60) {
    errors['name'] = 'Use de 2 a 60 caracteres.';
    return null;
  }
  return text;
}

/// Lista de inteiros 1..7 sem repetição (vazia remove o agendamento).
List<int>? _weekdays(Object? value, Map<String, String> errors) {
  const message =
      'Use uma lista de inteiros únicos de 1 (segunda) a 7 (domingo).';
  if (value is! List || value.length > 7) {
    errors['weekdays'] = message;
    return null;
  }
  final days = <int>{};
  for (final d in value) {
    if (d is! int || d < 1 || d > 7 || !days.add(d)) {
      errors['weekdays'] = message;
      return null;
    }
  }
  return days.toList()..sort();
}

Response _json(Object body) =>
    Response(200, body: jsonEncode(body), headers: apiHeaders);

Response _unauthorized() =>
    apiError(401, 'unauthorized', 'Acesso não autorizado.');

Response _invalid(Map<String, String> fields) => apiError(
  422,
  'validation_failed',
  'Confira os campos informados.',
  fields: fields,
);

Response _nameTaken() => apiError(
  409,
  'routine_name_taken',
  'Você já tem uma rotina com esse nome.',
  fields: {'name': 'Nome já usado.'},
);

Response _limit() => _invalid({
  'routines': 'Limite de $maxRoutinesPerProfile rotinas atingido.',
});
