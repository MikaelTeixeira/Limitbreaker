import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/local_api.dart';
import '../../onboarding/application/onboarding_service.dart';

final sessionDestinationProvider = Provider<SessionDestination>(
  (ref) => SessionDestination(ref.watch(onboardingServiceProvider)),
);

class SessionDestination {
  const SessionDestination(this._onboarding);

  final OnboardingService _onboarding;
  static const _storage = FlutterSecureStorage();

  Future<String> resolve() async {
    String? token;
    try {
      token = await _storage
          .read(key: 'local_api_session_token')
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
    } on MissingPluginException {
      return '/login';
    }
    if (token == null || token.isEmpty) return '/login';
    await LocalApi.instance.currentProfile();
    if (await LocalApi.instance.isAdministrator()) return '/admin';
    return await _onboarding.isComplete() ? '/home' : '/onboarding';
  }
}
