import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../routines/exercise_parser.dart';
import '../routines/routine_store.dart';
import '../workouts/workout_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const maxSetsPerWorkoutExercise = 100;
const _maxBodyBytes = 256 * 1024;
const _categories = {'strength', 'running', 'cycling', 'swimming'};
const _editable = [
  'category',
  'performedAt',
  'durationSeconds',
  'distanceMeters',
  'exercises',
];

/// Página padrão e máxima de `GET /workouts`.
const defaultWorkoutPageSize = 50;
const maxWorkoutPageSize = 100;
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Endpoints `/workouts`: lista paginada, criação, edição, exclusão lógica e
/// restauração em até 60 s.
///
/// Erros de validação mantêm o status 400 e o campo `error` do contrato
/// anterior; `code` e `fields` são acrescentados. Treino inexistente, de outro
/// perfil, excluído (em PATCH/DELETE) ou fora da janela (em restore) = 404.
class WorkoutRoutes {
  WorkoutRoutes({required this.resolveProfile, required this.store});

  final ProfileResolver resolveProfile;
  final WorkoutStore store;

  Future<Response> list(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final query = request.url.queryParameters;
    final errors = <String, String>{};
    final category = query['category'];
    if (category != null && !_categories.contains(category)) {
      errors['category'] = 'Categoria inválida.';
    }
    final limit = query.containsKey('limit')
        ? _int(query['limit'], 1, maxWorkoutPageSize)
        : defaultWorkoutPageSize;
    if (limit == null) errors['limit'] = 'Use de 1 a $maxWorkoutPageSize.';
    DateTime? before;
    if (query.containsKey('before')) {
      before = DateTime.tryParse(query['before']!)?.toUtc();
      if (before == null) errors['before'] = 'Data inválida.';
    }
    if (errors.isNotEmpty) return _invalid(errors);
    final items = await store.list(
      profileId,
      category: category,
      limit: limit!,
      before: before,
    );
    return Response.ok(
      jsonEncode({
        'items': [for (final w in items) w.toJson()],
        'next_before': items.length == limit
            ? items.last.performedAt.toUtc().toIso8601String()
            : null,
      }),
      headers: apiHeaders,
    );
  });

  Future<Response> create(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final body = await _readBody(request);
    if (body == null) return _invalid({});
    final errors = <String, String>{};
    final content = _validate(body, errors);
    if (errors.isNotEmpty) return _invalid(errors);
    final id = await store.create(
      profileId,
      category: content!.category,
      durationSeconds: content.durationSeconds,
      distanceMeters: content.distanceMeters,
      exercises: content.exercises,
    );
    return Response(201, body: jsonEncode({'id': id}), headers: apiHeaders);
  });

  /// Edita qualquer campo. Campos ausentes mantêm o valor atual; `exercises`
  /// presente substitui todos os exercícios e séries. O resultado final passa
  /// pelas mesmas validações do `POST`.
  Future<Response> update(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final body = await _readBody(request);
    if (body == null) return _invalid({});
    if (!_editable.any(body.containsKey)) {
      return _invalid({'body': 'Informe ao menos um campo para alterar.'});
    }
    final current = _uuid.hasMatch(id) ? await store.find(profileId, id) : null;
    if (current == null) return _notFound();
    final errors = <String, String>{};
    DateTime? performedAt;
    if (body.containsKey('performedAt')) {
      performedAt = _performedAt(body['performedAt']);
      if (performedAt == null) {
        errors['performedAt'] = 'Use uma data e hora válidas, não futuras.';
      }
    }
    final content = _validate({
      'category': current.category,
      'durationSeconds': current.durationSeconds,
      'distanceMeters': current.distanceMeters,
      'exercises': [for (final e in current.exercises) e.toJson()],
      for (final key in _editable)
        if (key != 'performedAt' && body.containsKey(key)) key: body[key],
    }, errors);
    if (errors.isNotEmpty) return _invalid(errors);
    final saved = await store.update(
      profileId,
      id,
      category: content!.category,
      performedAt: performedAt ?? current.performedAt,
      durationSeconds: content.durationSeconds,
      distanceMeters: content.distanceMeters,
      exercises: content.exercises,
    );
    return saved == null ? _notFound() : _json(saved);
  });

  Future<Response> delete(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final removed = _uuid.hasMatch(id) && await store.delete(profileId, id);
    return removed ? Response(204, headers: apiHeaders) : _notFound();
  });

  Future<Response> restore(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final workout = _uuid.hasMatch(id)
        ? await store.restore(profileId, id)
        : null;
    return workout == null ? _notFound() : _json(workout);
  });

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

class _Content {
  const _Content(
    this.category,
    this.durationSeconds,
    this.distanceMeters,
    this.exercises,
  );
  final String category;
  final int durationSeconds;
  final double? distanceMeters;
  final List<RoutineExercise> exercises;
}

/// Valida categoria, duração, distância e exercícios (regras do `POST`).
/// Acumula erros em [errors]; retorna nulo se houver algum.
_Content? _validate(Map<String, dynamic> body, Map<String, String> errors) {
  final before = errors.length;
  final category = body['category'];
  if (category is! String || !_categories.contains(category)) {
    errors['category'] = 'Categoria inválida.';
  }
  final duration = body['durationSeconds'] == null
      ? 0
      : _int(body['durationSeconds'], 0, 86400);
  if (duration == null) errors['durationSeconds'] = 'Use de 0 a 86400.';
  double? distance;
  if (body['distanceMeters'] != null) {
    distance = _number(body['distanceMeters'], 0.01, 1000000);
    if (distance == null) errors['distanceMeters'] = 'Distância inválida.';
  } else if (category != 'strength' && category is String) {
    errors['distanceMeters'] = 'Informe a distância.';
  }
  final exercises = category == 'strength'
      ? parseExercises(
          body['exercises'],
          errors,
          maxSets: maxSetsPerWorkoutExercise,
          minExercises: 0,
          acceptUniform: true,
        )
      : null;
  if (errors.length != before) return null;
  return _Content(
    category as String,
    duration!,
    distance,
    exercises ?? const [],
  );
}

/// Data do treino: ISO 8601, a partir de 2000 e sem passar de 5 min no futuro.
DateTime? _performedAt(Object? value) {
  final date = value is String ? DateTime.tryParse(value)?.toUtc() : null;
  if (date == null || date.year < 2000) return null;
  return date.isAfter(DateTime.now().add(const Duration(minutes: 5)))
      ? null
      : date;
}

Future<Map<String, dynamic>?> _readBody(Request request) async {
  final raw = await request.readAsString();
  if (raw.length > _maxBodyBytes) return null;
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

int? _int(Object? value, int min, int max) {
  final number = value is num ? value.toInt() : int.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

double? _number(Object? value, double min, double max) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

Response _json(LastWorkout workout) =>
    Response.ok(jsonEncode(workout.toJson()), headers: apiHeaders);

Response _notFound() =>
    apiError(404, 'workout_not_found', 'Treino não encontrado.');

Response _unauthorized() =>
    apiError(401, 'unauthorized', 'Acesso não autorizado.');

Response _invalid(Map<String, String> fields) => Response(
  400,
  body: jsonEncode({
    'error': 'Dados do treino inválidos.',
    'code': 'validation_failed',
    if (fields.isNotEmpty) 'fields': fields,
  }),
  headers: apiHeaders,
);
