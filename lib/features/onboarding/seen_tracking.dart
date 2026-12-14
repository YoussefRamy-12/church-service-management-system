import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const onboardingSeenClassServantV1Key = 'onboarding_seen_class_servant_v1';

final onboardingSeenTrackingProvider = Provider<OnboardingSeenTracking>(
  (ref) => OnboardingSeenTracking(),
);

/// Local-only completion tracking. No backend or sync integration.
class OnboardingSeenTracking {
  Future<bool> hasSeen(String key) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key) ?? false;
  }

  Future<void> markSeen(String key) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, true);
  }
}
