import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../domain/official_ranking.dart';

/// Ranking oficial da conta, calculado pelo servidor.
final officialRankingProvider = FutureProvider.autoDispose<OfficialRanking>(
  (ref) async => OfficialRanking.fromJson(await LocalApi.instance.myRanking()),
);

/// Progresso da própria conta (comparativo com amigos).
final myProgressProvider = FutureProvider.autoDispose<ProgressSummary>(
  (ref) async => ProgressSummary.fromJson(await LocalApi.instance.myProgress()),
);

/// Progresso de um amigo, por `profileId`.
final friendProgressProvider = FutureProvider.autoDispose
    .family<ProgressSummary, String>(
      (ref, profileId) async => ProgressSummary.fromJson(
        await LocalApi.instance.friendProgress(profileId),
      ),
    );
