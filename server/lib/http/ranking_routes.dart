import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import '../friends/friend_store.dart';
import '../ranking/ranking_store.dart';
import 'cors.dart';
import 'onboarding_routes.dart';

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Ranking oficial e progresso. A identidade vem só do token; o progresso de
/// terceiros só é entregue a amigos.
class RankingRoutes {
  RankingRoutes({
    required this.resolveProfile,
    required this.store,
    required this.friends,
  });

  final ProfileResolver resolveProfile;
  final RankingStore store;
  final FriendStore friends;

  Future<Response> ranking(Request request) => _guard(() async {
    final me = await resolveProfile(request);
    if (me == null) return _unauthorized();
    final r = (await store.rankings([me]))[me]!;
    return _json(200, {
      'totalScore': r.totalScore,
      'baseScore': r.baseScore,
      'achievementPoints': r.achievementPoints,
      'achievementBonus': r.achievementBonus,
      'provisional': r.provisional,
      'stage': r.stage.toJson(),
      'categories': [for (final c in r.categories) c.toJson()],
      'calculatedAt': DateTime.now().toUtc().toIso8601String(),
    });
  });

  Future<Response> myProgress(Request request) => _guard(() async {
    final me = await resolveProfile(request);
    if (me == null) return _unauthorized();
    final view = await store.progress(me);
    return view == null ? _unauthorized() : _json(200, view.toJson());
  });

  Future<Response> friendProgress(Request request, String profileId) =>
      _guard(() async {
        final me = await resolveProfile(request);
        if (me == null) return _unauthorized();
        final ok =
            _uuid.hasMatch(profileId) &&
            profileId.toLowerCase() != me.toLowerCase() &&
            await friends.areFriends(me, profileId.toLowerCase());
        final view = ok ? await store.progress(profileId.toLowerCase()) : null;
        return view == null
            ? apiError(404, 'friend_not_found', 'Amigo não encontrado.')
            : _json(200, view.toJson());
      });

  Future<Response> _guard(Future<Response> Function() action) async {
    try {
      return await action();
    } catch (error) {
      stderr.writeln('Ranking request failed: ${error.runtimeType}');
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
