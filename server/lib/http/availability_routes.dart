import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';

import '../auth/register_fields.dart';
import '../friends/friend_code.dart';
import 'cors.dart';

/// Consulta pública dos identificadores de cadastro, limitada por IP.
class AvailabilityRoutes {
  AvailabilityRoutes(
    this._db, {
    AttemptLimiter? limiter,
    String Function(Request)? clientIp,
  }) : _limiter =
           limiter ??
           AttemptLimiter(max: 60, window: const Duration(minutes: 1)),
       _clientIp = clientIp ?? _connectionIp;

  final Connection _db;
  final AttemptLimiter _limiter;
  final String Function(Request) _clientIp;

  Future<Response> check(Request request) async {
    if (!_limiter.tryAcquire(_clientIp(request))) {
      return _json(429, {'code': 'rate_limited'});
    }

    final query = request.url.queryParametersAll;
    final hasEmail = query.containsKey('email');
    final hasUsername = query.containsKey('username');
    final email = hasEmail && query['email']!.length == 1
        ? registrationEmail(query['email']!.single)
        : null;
    final username = hasUsername && query['username']!.length == 1
        ? registrationUsername(query['username']!.single)
        : null;
    final fields = <String, String>{};
    if (hasEmail && email == null)
      fields['email'] = 'Informe um e-mail válido.';
    if (hasUsername && username == null) {
      fields['username'] = 'Informe um usuário válido.';
    }
    if (!hasEmail && !hasUsername) {
      fields['email'] = 'Informe e-mail ou usuário.';
    }
    if (fields.isNotEmpty) {
      return _json(422, {'code': 'validation_failed', 'fields': fields});
    }

    final result = <String, Object>{};
    if (email != null) {
      final rows = await _db.execute(
        Sql.named(
          'select exists(select 1 from app_profiles where lower(email) = @email)',
        ),
        parameters: {'email': email},
      );
      result['email'] = {'available': rows.single[0] != true};
    }
    if (username != null) {
      final rows = await _db.execute(
        Sql.named(
          'select exists(select 1 from users where lower(username) = @username)',
        ),
        parameters: {'username': username},
      );
      result['username'] = {'available': rows.single[0] != true};
    }
    return _json(200, result);
  }
}

String _connectionIp(Request request) {
  final connection = request.context['shelf.io.connection_info'];
  if (connection is HttpConnectionInfo) return connection.remoteAddress.address;
  return 'unknown';
}

Response _json(int status, Object body) =>
    Response(status, body: jsonEncode(body), headers: apiHeaders);
