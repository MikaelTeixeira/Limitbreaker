import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../routines/exercise_parser.dart';
import '../workouts/workout_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const maxSetsPerWorkoutExercise = 100;
const _maxBodyBytes = 256 * 1024;
const _categories = {'strength', 'running', 'cycling', 'swimming'};

/// Endpoints `GET /workouts` e `POST /workouts`.
///
/// Erros de validação mantêm o status 400 e o campo `error` do contrato
/// anterior; `code` e `fields` são acrescentados.
class WorkoutRoutes {
  WorkoutRoutes({required this.resolveProfile, required this.store});

  final ProfileResolver resolveProfile;
  final WorkoutStore store;

  Future<Response> list(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final items = await store.list(profileId);
    return Response.ok(
      jsonEncode({
        'items': [for (final w in items) w.toJson()],
      }),
      headers: apiHeaders,
    );
  });

  Future<Response> create(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final raw = await request.readAsString();
    Object? decoded;
    try {
      decoded = raw.length > _maxBodyBytes ? null : jsonDecode(raw);
    } on FormatException {
      decoded = null;
    }
    if (decoded is! Map<String, dynamic>) return _invalid({});
    final body = decoded;
    final errors = <String, String>{};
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
    if (errors.isNotEmpty) return _invalid(errors);
    final id = await store.create(
      profileId,
      category: category as String,
      durationSeconds: duration!,
      distanceMeters: distance,
      exercises: exercises ?? const [],
    );
    return Response(201, body: jsonEncode({'id': id}), headers: apiHeaders);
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

int? _int(Object? value, int min, int max) {
  final number = value is num ? value.toInt() : int.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

double? _number(Object? value, double min, double max) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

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
