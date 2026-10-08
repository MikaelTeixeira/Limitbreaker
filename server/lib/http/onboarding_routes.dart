import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../onboarding/onboarding_store.dart';
import '../onboarding/onboarding_validator.dart';
import '../onboarding/workout_catalog.dart';
import 'cors.dart';

/// Resolve o perfil da sessão a partir do cabeçalho Authorization, ou nulo.
typedef ProfileResolver = Future<String?> Function(Request request);

const _maxBodyBytes = 64 * 1024;

/// Endpoints `/me/onboarding` e `/me/workout-suggestions`.
///
/// A identidade vem somente de [resolveProfile]; nada do corpo ou da URL
/// escolhe o perfil. Corpos, descrições e dados de saúde nunca são logados.
class OnboardingRoutes {
  OnboardingRoutes({required this.resolveProfile, required this.store});

  final ProfileResolver resolveProfile;
  final OnboardingStore store;

  Future<Response> get(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final data = await store.find(profileId);
    return data == null ? _notFound() : _json(data.toJson());
  });

  Future<Response> put(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final raw = await request.readAsString();
    if (raw.length > _maxBodyBytes) {
      return apiError(
        413,
        'payload_too_large',
        'Corpo da requisição grande demais.',
      );
    }
    Object? body;
    try {
      body = jsonDecode(raw);
    } on FormatException {
      return apiError(400, 'invalid_json', 'JSON inválido.');
    }
    final parsed = parseOnboarding(body);
    if (parsed.data == null) {
      return apiError(
        422,
        'validation_failed',
        'Confira os campos do onboarding.',
        fields: parsed.errors,
      );
    }
    final saved = await store.save(profileId, parsed.data!);
    return _json(saved.toJson());
  });

  Future<Response> suggestions(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final data = await store.find(profileId);
    if (data == null) return _notFound();
    return _json({
      'trainingProfile': data.trainingProfile,
      'primarySport': data.primarySport,
      'items': workoutSuggestionsFor(
        trainingProfile: data.trainingProfile,
        primarySport: data.primarySport,
      ),
    });
  });

  /// Converte falhas inesperadas em erro genérico, sem repassar detalhes do
  /// banco (que poderiam conter valores de saúde).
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

Response _json(Object body) =>
    Response(200, body: jsonEncode(body), headers: apiHeaders);

Response _unauthorized() =>
    apiError(401, 'unauthorized', 'Acesso não autorizado.');

Response _notFound() =>
    apiError(404, 'onboarding_not_found', 'Onboarding ainda não concluído.');

/// Erro padronizado: `{error, code, fields?}`. `error` mantém compatibilidade
/// com os demais endpoints da API.
Response apiError(
  int status,
  String code,
  String message, {
  Map<String, String>? fields,
}) => Response(
  status,
  body: jsonEncode({
    'error': message,
    'code': code,
    if (fields != null) 'fields': fields,
  }),
  headers: apiHeaders,
);
