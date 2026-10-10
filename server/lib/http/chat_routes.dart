import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../chat/chat_store.dart';
import '../friends/friend_code.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

const _maxBodyBytes = 16 * 1024;
const _maxMessageChars = 2000;
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Endpoints de chat entre amigos. A identidade vem somente do token; ids do
/// cliente só valem após checagem de pertencimento ou amizade no store.
class ChatRoutes {
  ChatRoutes({
    required this.resolveProfile,
    required this.store,
    AttemptLimiter? limiter,
  }) : limiter =
           limiter ??
           AttemptLimiter(max: 30, window: const Duration(minutes: 1));

  final ProfileResolver resolveProfile;
  final ChatStore store;

  /// Limite de mensagens por perfil (padrão 30 por minuto, em memória).
  final AttemptLimiter limiter;

  Future<Response> list(Request request) => _guard(request, (me) async {
    final items = await store.list(me);
    return _json(200, {
      'items': [for (final c in items) c.toJson()],
    });
  });

  Future<Response> create(Request request) => _guard(request, (me) async {
    final body = await _readBody(request);
    if (body is Response) return body;
    final map = body as Map<String, dynamic>;
    final kind = map['kind'];
    if (kind == 'direct') {
      final friend = map['friendProfileId'];
      if (friend is! String ||
          !_uuid.hasMatch(friend) ||
          friend.toLowerCase() == me) {
        return _invalid({'friendProfileId': 'Informe o perfil de um amigo.'});
      }
      final (view, created) = await store.openDirect(me, friend.toLowerCase());
      return _json(created ? 201 : 200, view.toJson());
    }
    if (kind == 'group') {
      final errors = <String, String>{};
      final title = map['title'] is String
          ? (map['title'] as String).trim()
          : '';
      if (title.length < 2 || title.length > 60) {
        errors['title'] = 'Use de 2 a 60 caracteres.';
      }
      final ids = _profileIds(
        map['memberProfileIds'],
        me,
        'memberProfileIds',
        errors,
      );
      if (errors.isNotEmpty) return _invalid(errors);
      return _json(201, (await store.createGroup(me, title, ids!)).toJson());
    }
    return _invalid({'kind': 'Use direct ou group.'});
  });

  Future<Response> messages(Request request, String id) =>
      _guard(request, (me) async {
        final q = request.url.queryParameters;
        final errors = <String, String>{};
        var limit = 50;
        if (q.containsKey('limit')) {
          final parsed = int.tryParse(q['limit']!);
          if (parsed == null || parsed < 1 || parsed > 100) {
            errors['limit'] = 'Use um inteiro de 1 a 100.';
          } else {
            limit = parsed;
          }
        }
        DateTime? before;
        if (q.containsKey('before')) {
          before = DateTime.tryParse(q['before']!);
          if (before == null) errors['before'] = 'Use uma data ISO 8601.';
        }
        if (errors.isNotEmpty) return _invalid(errors);
        final result = _uuid.hasMatch(id)
            ? await store.messages(
                me,
                id.toLowerCase(),
                limit: limit,
                before: before,
              )
            : null;
        if (result == null) return _notFound();
        final (items, next) = result;
        return _json(200, {
          'items': [for (final m in items) m.toJson()],
          'next_before': next?.toUtc().toIso8601String(),
        });
      });

  Future<Response> send(Request request, String id) =>
      _guard(request, (me) async {
        if (!limiter.tryAcquire(me)) {
          return apiError(
            429,
            'rate_limited',
            'Muitas mensagens. Aguarde um instante.',
          );
        }
        final body = await _readBody(request);
        if (body is Response) return body;
        final raw = (body as Map<String, dynamic>)['body'];
        final text = raw is String ? raw.trim() : '';
        if (text.isEmpty || text.length > _maxMessageChars) {
          return _invalid({'body': 'Use de 1 a $_maxMessageChars caracteres.'});
        }
        final message = _uuid.hasMatch(id)
            ? await store.send(me, id.toLowerCase(), text)
            : null;
        return message == null ? _notFound() : _json(201, message.toJson());
      });

  Future<Response> addMembers(Request request, String id) =>
      _guard(request, (me) async {
        final body = await _readBody(request);
        if (body is Response) return body;
        final errors = <String, String>{};
        final ids = _profileIds(
          (body as Map<String, dynamic>)['profileIds'],
          me,
          'profileIds',
          errors,
        );
        if (errors.isNotEmpty) return _invalid(errors);
        final view = _uuid.hasMatch(id)
            ? await store.addMembers(me, id.toLowerCase(), ids!)
            : null;
        return view == null ? _notFound() : _json(200, view.toJson());
      });

  Future<Response> removeMember(Request request, String id, String profileId) =>
      _guard(request, (me) async {
        final removed = _uuid.hasMatch(id) && _uuid.hasMatch(profileId)
            ? await store.removeMember(
                me,
                id.toLowerCase(),
                profileId.toLowerCase(),
              )
            : false;
        return removed ? Response(204, headers: apiHeaders) : _notFound();
      });

  Future<Response> deleteMessage(Request request, String id) => _guard(
    request,
    (me) async {
      final removed =
          _uuid.hasMatch(id) && await store.deleteMessage(me, id.toLowerCase());
      return removed
          ? Response(204, headers: apiHeaders)
          : apiError(404, 'message_not_found', 'Mensagem não encontrada.');
    },
  );

  /// Autentica, executa e traduz [ChatException] no contrato de erros.
  Future<Response> _guard(
    Request request,
    Future<Response> Function(String me) action,
  ) async {
    try {
      final me = await resolveProfile(request);
      if (me == null) {
        return apiError(401, 'unauthorized', 'Acesso não autorizado.');
      }
      return await action(me.toLowerCase());
    } on ChatException catch (e) {
      return switch (e.failure) {
        ChatFailure.notFound => _notFound(),
        ChatFailure.forbidden => apiError(
          403,
          'forbidden',
          'Apenas administradores podem fazer isso.',
        ),
        ChatFailure.notFriends => apiError(
          409,
          'not_friends',
          'Só é possível conversar com amigos.',
        ),
        ChatFailure.directConversation => apiError(
          409,
          'direct_conversation',
          'Conversas diretas não têm membros para gerenciar.',
        ),
        ChatFailure.memberLimit => apiError(
          409,
          'member_limit_reached',
          'Limite de $maxGroupMembers membros por grupo.',
        ),
        ChatFailure.invalid => _invalid({
          e.field ?? 'body': e.message ?? 'Inválido.',
        }),
      };
    } catch (_) {
      return apiError(
        500,
        'internal_error',
        'Não foi possível concluir a operação.',
      );
    }
  }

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
}

/// Lista de uuids distintos (sem o próprio perfil), 1..19 itens.
List<String>? _profileIds(
  Object? value,
  String me,
  String field,
  Map<String, String> errors,
) {
  if (value is List && value.every((e) => e is String && _uuid.hasMatch(e))) {
    final ids = {for (final e in value) (e as String).toLowerCase()}
      ..remove(me);
    if (ids.isNotEmpty && ids.length < maxGroupMembers) return ids.toList();
  }
  errors[field] = 'Informe de 1 a ${maxGroupMembers - 1} ids de amigos.';
  return null;
}

Response _json(int status, Object body) =>
    Response(status, body: jsonEncode(body), headers: apiHeaders);

Response _notFound() =>
    apiError(404, 'conversation_not_found', 'Conversa não encontrada.');

Response _invalid(Map<String, String> fields) => apiError(
  422,
  'validation_failed',
  'Confira os campos informados.',
  fields: fields,
);
