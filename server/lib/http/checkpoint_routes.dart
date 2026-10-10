import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../checkpoints/checkpoint_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const _maxBodyBytes = 16 * 1024;
const _maxValue = 9999999999.99;
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Endpoints `/checkpoints`. A identidade vem somente do token.
class CheckpointRoutes {
  CheckpointRoutes({required this.resolveProfile, required this.store});

  final ProfileResolver resolveProfile;
  final CheckpointStore store;

  Future<Response> list(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final items = await store.list(profileId);
    return _json(200, {
      'items': [for (final c in items) c.toJson()],
    });
  });

  Future<Response> create(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final (body, failure) = await _readBody(request);
    if (body == null) return failure!;
    final errors = <String, String>{};
    final title = _title(body['title'], errors);
    final target = _number(body['targetValue'], 'targetValue', errors);
    final unit = body.containsKey('unit') ? _unit(body['unit'], errors) : null;
    if (errors.isNotEmpty) return _invalid(errors);
    try {
      final created = await store.create(profileId, title!, target!, unit);
      return _json(201, created.toJson());
    } on CheckpointLimitReached {
      return apiError(
        409,
        'checkpoint_limit_reached',
        'Limite de $maxCheckpointsPerProfile checkpoints atingido.',
      );
    }
  });

  Future<Response> update(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final (body, failure) = await _readBody(request);
    if (body == null) return failure!;
    final errors = <String, String>{};
    const known = ['title', 'targetValue', 'unit', 'currentValue'];
    if (!known.any(body.containsKey)) {
      errors['body'] = 'Informe ao menos um campo para alterar.';
    }
    final title = body.containsKey('title')
        ? _title(body['title'], errors)
        : null;
    final target = body.containsKey('targetValue')
        ? _number(body['targetValue'], 'targetValue', errors)
        : null;
    final current = body.containsKey('currentValue')
        ? _number(body['currentValue'], 'currentValue', errors, allowZero: true)
        : null;
    final setUnit = body.containsKey('unit');
    final unit = setUnit ? _unit(body['unit'], errors) : null;
    if (errors.isNotEmpty) return _invalid(errors);
    final updated = _uuid.hasMatch(id)
        ? await store.update(
            profileId,
            id,
            CheckpointPatch(
              title: title,
              targetValue: target,
              currentValue: current,
              unit: unit,
              setUnit: setUnit,
            ),
          )
        : null;
    return updated == null ? _notFound() : _json(200, updated.toJson());
  });

  Future<Response> delete(Request request, String id) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final removed = _uuid.hasMatch(id) && await store.delete(profileId, id);
    return removed ? Response(204, headers: apiHeaders) : _notFound();
  });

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

String? _title(Object? value, Map<String, String> errors) {
  final text = value is String ? value.trim() : '';
  if (text.length < 2 || text.length > 80) {
    errors['title'] = 'Use de 2 a 80 caracteres.';
    return null;
  }
  return text;
}

/// Unidade opcional: nula/vazia limpa; no máximo 20 caracteres.
String? _unit(Object? value, Map<String, String> errors) {
  if (value == null) return null;
  final text = value is String ? value.trim() : null;
  if (text == null || text.length > 20) {
    errors['unit'] = 'Use até 20 caracteres.';
    return null;
  }
  return text.isEmpty ? null : text;
}

double? _number(
  Object? value,
  String field,
  Map<String, String> errors, {
  bool allowZero = false,
}) {
  if (value is num &&
      value.isFinite &&
      value <= _maxValue &&
      (allowZero ? value >= 0 : value > 0)) {
    return value.toDouble();
  }
  errors[field] = allowZero
      ? 'Use um número maior ou igual a 0.'
      : 'Use um número maior que 0.';
  return null;
}

Response _json(int status, Object body) =>
    Response(status, body: jsonEncode(body), headers: apiHeaders);

Response _unauthorized() =>
    apiError(401, 'unauthorized', 'Acesso não autorizado.');

Response _notFound() =>
    apiError(404, 'checkpoint_not_found', 'Checkpoint não encontrado.');

Response _invalid(Map<String, String> fields) => apiError(
  422,
  'validation_failed',
  'Confira os campos informados.',
  fields: fields,
);
