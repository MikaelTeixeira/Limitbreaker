import 'dart:convert';

import 'package:http/http.dart' as http;

import '../friends/friends_fake_api.dart';

const meId = 'me';
const baseTime = '2026-10-10T12:00:00Z';

Map<String, dynamic> message(
  String id,
  int minute, {
  String sender = 'friend',
  String name = 'Ana',
  String? body,
}) => {
  'id': id,
  'senderProfileId': sender,
  'senderName': name,
  'body': body ?? 'texto $id',
  'createdAt': DateTime.utc(2026, 10, 10, 12, minute).toIso8601String(),
};

Map<String, dynamic> conversation(
  String id, {
  String kind = 'direct',
  String title = 'Ana',
  int unread = 0,
  List<Map<String, dynamic>>? members,
  Map<String, dynamic>? last,
}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'members':
      members ??
      [
        {'profileId': meId, 'displayName': 'Eu Mesmo'},
        {'profileId': 'friend', 'displayName': 'Ana'},
      ],
  'unreadCount': unread,
  'lastMessageAt': baseTime,
  'lastMessage': ?last,
};

/// API de chat simulada; reaproveita a de amigos (código, amigos, convites).
class FakeChatApi extends FakeFriendsApi {
  List<Map<String, dynamic>> conversations = [];

  /// Mensagens por conversa (qualquer ordem; a API devolve recentes primeiro).
  Map<String, List<Map<String, dynamic>>> messages = {};
  bool failConversations = false;
  bool failMessages = false;
  int messagesCalls = 0;
  int sendCalls = 0;
  int conversationsCalls = 0;

  /// Erro para o próximo `POST .../messages` (status, code).
  (int, String?)? sendError;
  (int, String?)? memberError;
  (int, String?)? deleteError;
  (int, String?)? createError;
  String? lastBeforeParam;

  http.Response _err((int, String?) e) => http.Response(
    jsonEncode({'error': 'ERRO CRU DO SERVIDOR', 'code': e.$2}),
    e.$1,
  );

  @override
  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path;
    final convMsgs = RegExp(
      r'^/conversations/([^/]+)/messages$',
    ).firstMatch(path);
    if (path == '/conversations' && r.method == 'GET') {
      conversationsCalls++;
      requests.add(r);
      if (failConversations) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'items': conversations}), 200);
    }
    if (path == '/conversations' && r.method == 'POST') {
      requests.add(r);
      if (createError != null) return _err(createError!);
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final created = conversation(
        'new-conv',
        kind: body['kind'] as String,
        title: (body['title'] as String?) ?? 'Ana',
      );
      conversations = [...conversations, created];
      return http.Response(jsonEncode(created), 201);
    }
    if (convMsgs != null && r.method == 'GET') {
      requests.add(r);
      messagesCalls++;
      if (failMessages) return http.Response('{"error":"x"}', 500);
      final id = convMsgs.group(1)!;
      final limit = int.parse(r.url.queryParameters['limit'] ?? '50');
      lastBeforeParam = r.url.queryParameters['before'];
      final before = lastBeforeParam == null
          ? null
          : DateTime.parse(lastBeforeParam!);
      final sorted = [...(messages[id] ?? [])]
        ..sort(
          (a, b) => DateTime.parse(
            '${b['createdAt']}',
          ).compareTo(DateTime.parse('${a['createdAt']}')),
        );
      final filtered = [
        for (final m in sorted)
          if (before == null ||
              DateTime.parse('${m['createdAt']}').isBefore(before))
            m,
      ];
      final page = filtered.take(limit).toList();
      final more = filtered.length > page.length;
      return http.Response(
        jsonEncode({
          'items': page,
          'next_before': more ? page.last['createdAt'] : null,
        }),
        200,
      );
    }
    if (convMsgs != null && r.method == 'POST') {
      requests.add(r);
      sendCalls++;
      if (sendError != null) return _err(sendError!);
      final id = convMsgs.group(1)!;
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final next = (messages[id]?.length ?? 0) + 100;
      final created = message(
        'sent-$next',
        59,
        sender: meId,
        name: 'Eu Mesmo',
        body: body['body'] as String,
      );
      messages[id] = [...?messages[id], created];
      return http.Response(jsonEncode(created), 201);
    }
    final del = RegExp(r'^/messages/([^/]+)$').firstMatch(path);
    if (del != null && r.method == 'DELETE') {
      requests.add(r);
      if (deleteError != null) return _err(deleteError!);
      final id = del.group(1);
      for (final k in messages.keys) {
        messages[k] = [
          for (final m in messages[k]!)
            if (m['id'] != id) m,
        ];
      }
      return http.Response('', 204);
    }
    final members = RegExp(
      r'^/conversations/([^/]+)/members(?:/([^/]+))?$',
    ).firstMatch(path);
    if (members != null) {
      requests.add(r);
      if (memberError != null) return _err(memberError!);
      final id = members.group(1)!;
      if (r.method == 'POST') {
        final ids = (jsonDecode(r.body) as Map)['profileIds'] as List;
        conversations = [
          for (final c in conversations)
            if (c['id'] == id)
              {
                ...c,
                'members': [
                  ...(c['members'] as List),
                  for (final p in ids) {'profileId': p, 'displayName': '$p'},
                ],
              }
            else
              c,
        ];
        return http.Response(
          jsonEncode(conversations.firstWhere((c) => c['id'] == id)),
          200,
        );
      }
      if (r.method == 'DELETE') {
        final target = members.group(2);
        conversations = [
          for (final c in conversations)
            if (c['id'] == id)
              {
                ...c,
                'members': [
                  for (final m in c['members'] as List)
                    if (m['profileId'] != target) m,
                ],
              }
            else
              c,
        ];
        return http.Response('', 204);
      }
    }
    return super.handle(r);
  }
}
