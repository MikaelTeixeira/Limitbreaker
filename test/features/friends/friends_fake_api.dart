import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/friends/application/friends_providers.dart';
import 'package:limit_breaker/features/friends/domain/friends_domain.dart';
import 'package:limit_breaker/shared/data/local_api.dart';

const myCode = 'LB-ABCDEFGH';

Map<String, dynamic> person(
  String id,
  String name, {
  int workouts = 0,
  int streak = 0,
  double score = 0,
}) => {
  'profileId': id,
  'displayName': name,
  'username': 'user_$id',
  'workoutsLast30Days': workouts,
  'streakDays': streak,
  'totalScore': score,
  'lastWorkoutAt': null,
};

Map<String, dynamic> invite(
  String id,
  String name, {
  String direction = 'received',
}) => {
  'id': id,
  'direction': direction,
  'displayName': name,
  'username': 'user_$id',
  'status': 'pending',
};

/// API de amigos simulada em memória (sem rede real).
class FakeFriendsApi {
  Map<String, dynamic> me = person('me', 'Eu Mesmo', workouts: 4, streak: 2);
  List<Map<String, dynamic>> friends = [];
  List<Map<String, dynamic>> invites = [];
  bool failFriends = false;
  bool failCode = false;
  bool failInvites = false;

  /// Se definido, `POST /friends/requests` responde com este status/código.
  int? sendStatus;
  String? sendCode;

  /// Corpo bruto (não JSON) para `POST /friends/requests`, se definido.
  String? sendRaw;
  String? writeError;
  int friendsCalls = 0;
  final requests = <http.Request>[];

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    if (path == '/me/ranking') {
      return http.Response('{"totalScore":0,"stage":{}}', 200);
    }
    if (path == '/me/progress' ||
        (path.endsWith('/progress') && path.startsWith('/friends/'))) {
      final mine = path == '/me/progress';
      return http.Response(
        jsonEncode({
          'profileId': mine ? 'me' : r.url.pathSegments[1],
          'displayName': mine ? 'Eu Mesmo' : 'Ana',
          'username': mine ? 'me' : 'ana',
          'stage': {'metal': 'iron', 'number': 1},
          'weeks': <Object>[],
        }),
        200,
      );
    }
    if (path == '/friends' && r.method == 'GET') {
      friendsCalls++;
      if (failFriends) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'me': me, 'items': friends}), 200);
    }
    if (path == '/me/friend-code') {
      if (failCode) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'code': myCode}), 200);
    }
    if (path == '/friends/requests' && r.method == 'GET') {
      if (failInvites) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'items': invites}), 200);
    }
    if (path == '/friends/requests' && r.method == 'POST') {
      if (sendStatus != null && sendRaw != null) {
        return http.Response(sendRaw!, sendStatus!);
      }
      if (sendStatus != null) {
        return http.Response(
          jsonEncode({'error': 'MENSAGEM CRUA DO SERVIDOR', 'code': sendCode}),
          sendStatus!,
        );
      }
      return http.Response(
        jsonEncode(invite('new', 'Novo', direction: 'sent')),
        201,
      );
    }
    final action = RegExp(
      r'^/friends/requests/([^/]+)/(accept|decline)$',
    ).firstMatch(path);
    if (action != null && r.method == 'POST') {
      if (writeError != null) {
        return http.Response(
          jsonEncode({'error': 'CRU', 'code': writeError}),
          404,
        );
      }
      final id = action.group(1);
      final found = invites.firstWhere((i) => i['id'] == id);
      invites = [
        for (final i in invites)
          if (i['id'] != id) i,
      ];
      if (action.group(2) == 'accept') {
        friends = [
          ...friends,
          person('f-$id', '${found['displayName']}', workouts: 1),
        ];
      }
      return http.Response(jsonEncode({...found, 'status': 'done'}), 200);
    }
    if (path.startsWith('/friends/') && r.method == 'DELETE') {
      final id = r.url.pathSegments.last;
      friends = [
        for (final f in friends)
          if (f['profileId'] != id) f,
      ];
      return http.Response('', 204);
    }
    if (path.startsWith('/routines/today')) {
      return http.Response('{"items":[]}', 200);
    }
    throw StateError('Rota inesperada: ${r.method} $path');
  }
}

/// Busca única dos convites (sem o laço de 30 s, que deixaria um timer
/// pendente no teste); invalida como o provider real após cada ação.
final singleShotInvitesOverride = pendingInvitesPollingProvider.overrideWith((
  ref,
) async* {
  yield [
    for (final item in await LocalApi.instance.listFriendRequests())
      FriendInvite.fromJson(item),
  ];
});

/// Monta [home] com o fake API e executa [body] dentro do cliente HTTP.
Future<void> pumpWithApi(
  WidgetTester tester,
  FakeFriendsApi api,
  Widget home,
  Future<void> Function() body, {
  double scale = 1,
  List<Override> overrides = const [],
  Size size = const Size(390, 2400),
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-sintetico',
  });
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [singleShotInvitesOverride, ...overrides],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await body();
  }, () => MockClient(api.handle));
}
