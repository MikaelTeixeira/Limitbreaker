import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import '../../onboarding/domain/questionnaires.dart';
import '../../ranking/domain/ranking_calculator.dart';

/// Nível inicial derivado do questionário esportivo; nulo se pendente.
final initialStageProvider = FutureProvider<RankingStage?>((ref) async {
  final onboarding = await LocalApi.instance.getOnboarding();
  final raw = onboarding?['performance'];
  if (raw is! Map) return null;
  final answers = <String, String>{
    for (final e in raw.entries)
      if (e.value is String) e.key.toString(): e.value as String,
  };
  return const QuestionnaireScoring().initialStage(answers);
});
