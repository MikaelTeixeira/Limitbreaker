import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/data/local_api.dart';
import 'onboarding_submission.dart';

final onboardingServiceProvider = Provider<OnboardingService>(
  (ref) => OnboardingService(LocalApi.instance),
);

class OnboardingService {
  const OnboardingService(this._api);
  final LocalApi _api;

  Future<bool> isComplete() async => await _api.getOnboarding() != null;

  Future<Map<String, dynamic>> currentProfile() => _api.currentProfile();

  Future<void> save(OnboardingSubmission submission) =>
      _api.saveOnboarding(submission.toJson());

  Future<List<Map<String, dynamic>>> suggestions() async {
    final body = await _api.workoutSuggestions();
    return (body['items'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }
}

final workoutSuggestionsProvider = FutureProvider<List<Map<String, dynamic>>>(
  (ref) => ref.watch(onboardingServiceProvider).suggestions(),
);
