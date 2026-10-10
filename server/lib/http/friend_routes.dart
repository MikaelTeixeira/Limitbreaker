import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../friends/friend_code.dart';
import '../friends/friend_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const _maxBodyBytes = 4 * 1024;
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Endpoints de amigos. A identidade vem somente do token; ids vindos do
/// cliente só servem de alvo e são sempre filtrados pelo perfil da sessão.
class FriendRoutes {
  FriendRoutes({
    required this.resolveProfile,
    required this.store,
    AttemptLimiter? limiter,
  }) : limiter = limiter ?? AttemptLimiter();

  final ProfileResolver resolveProfile;
  final FriendStore store;

  /// Limite de `POST /friends/requests` por perfil (anti-enumeração de código).
  final AttemptLimiter limiter;

  Future<Response> code(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final code = await store.friendCode(profileId);
    return code == null ? _unauthorized() : _json(200, {'code': code});
  });

  Future<Response> sendRequest(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    if (!limiter.tryAcquire(profileId)) {
      return apiError(
        429,
        'rate_limited',
        'Muitas tentativas. Tente novamente mais tarde.',
      );
    }
    final body = await _readBody(request);
    if (body is Response) return body;
    final code = normalizeFriendCode((body as Map)['code']);
    if (code == null) {
      return _invalid({'code': 'Código de amigo inválido.'});
    }
    try {
      final created = await store.send(profileId, code);
      return _json(201, created.toJson());
    } on FriendException catch (e) {
      return _failure(e.failure);
    }
  });

  Future<Response> listRequests(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final items = await store.pending(profileId);
    return _json(200, {
      'items': [for (final r in items) r.toJson()],
    });
  });

  Future<Response> accept(Request request, String id) =>
      _respond(request, id, accept: true);

  Future<Response> decline(Request request, String id) =>
      _respond(request, id, accept: false);

  Future<Response> _respond(
    Request request,
    String id, {
    required bool accept,
  }) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    try {
      final view = _uuid.hasMatch(id)
          ? await store.respond(profileId, id, accept: accept)
          : null;
      return view == null
          ? apiError(404, 'request_not_found', 'Convite não encontrado.')
          : _json(200, view.toJson());
    } on FriendException catch (e) {
      return _failure(e.failure);
    }
  });

  Future<Response> list(Request request) => _guard(() async {
    final profileId = await resolveProfile(request);
    if (profileId == null) return _unauthorized();
    final (me, friends) = await store.friends(profileId);
    return _json(200, {
      'me': me.toJson(),
      'items': [for (final f in friends) f.toJson()],
    });
  });

  Future<Response> remove(Request request, String profileId) =>
      _guard(() async {
        final me = await resolveProfile(request);
        if (me == null) return _unauthorized();
        final removed =
            _uuid.hasMatch(profileId) && await store.remove(me, profileId);
        return removed
            ? Response(204, headers: apiHeaders)
            : apiError(404, 'friend_not_found', 'Amigo não encontrado.');
      });

  /// Mapa do contrato. `codeNotFound` é sempre a mesma resposta.
  Response _failure(FriendFailure failure) => switch (failure) {
    FriendFailure.codeNotFound => apiError(
      404,
      'code_not_found',
      'Código de amigo não encontrado.',
    ),
    FriendFailure.selfRequest => apiError(
      422,
      'self_request',
      'Você não pode adicionar a si mesmo.',
    ),
    FriendFailure.alreadyFriends => apiError(
      409,
      'already_friends',
      'Vocês já são amigos.',
    ),
    FriendFailure.requestPending => apiError(
      409,
      'request_pending',
      'Já existe um convite pendente entre vocês.',
    ),
    FriendFailure.limitReached => apiError(
      409,
      'friend_limit_reached',
      'Limite de amigos ou convites atingido.',
    ),
  };

  /// Corpo JSON como mapa, ou a resposta de erro.
  Future<Object> _readBody(Request request) async {
    final raw = await request.readAsString();
    if (raw.length > _maxBodyBytes) {
      return apiError(
        413,
        'payload_too_large',
        'Corpo da requisição grande demais.',
      );
    }
    try {
      final body = jsonDecode(raw);
      if (body is Map<String, dynamic>) return body;
    } on FormatException {
      // cai no erro padronizado abaixo
    }
    return apiError(400, 'invalid_json', 'JSON inválido.');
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

Response _json(int status, Object body) =>
    Response(status, body: jsonEncode(body), headers: apiHeaders);

Response _unauthorized() =>
    apiError(401, 'unauthorized', 'Acesso não autorizado.');

Response _invalid(Map<String, String> fields) => apiError(
  422,
  'validation_failed',
  'Confira os campos informados.',
  fields: fields,
);
