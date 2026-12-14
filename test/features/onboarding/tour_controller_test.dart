import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:church_service_management_system/features/onboarding/tour_controller.dart';
import 'package:church_service_management_system/features/onboarding/seen_tracking.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Onboarding seen tracking', () {
    test('defaults to unseen and persists the completed flag locally', () async {
      final tracking = OnboardingSeenTracking();

      expect(await tracking.hasSeen(onboardingSeenClassServantV1Key), isFalse);

      await tracking.markSeen(onboardingSeenClassServantV1Key);

      expect(await tracking.hasSeen(onboardingSeenClassServantV1Key), isTrue);
    });
  });

  group('Onboarding tour selection', () {
    test('selects a class servant tour and no tour for other roles', () {
      expect(tourStepsForRole('class_servant', isMobile: true), isNotEmpty);
      expect(tourStepsForRole('class_servant', isMobile: false), isNotEmpty);
      expect(tourStepsForRole('overall_leader', isMobile: true), isEmpty);
      expect(tourStepsForRole('overall_helper', isMobile: false), isEmpty);
      expect(tourStepsForRole('stage_leader', isMobile: true), isEmpty);
      expect(tourStepsForRole(null, isMobile: false), isEmpty);
    });

    test('uses separate mobile and desktop step sequences', () {
      final mobile = tourStepsForRole('class_servant', isMobile: true);
      final desktop = tourStepsForRole('class_servant', isMobile: false);

      expect(mobile.map((step) => step.id), isNot(equals(desktop.map((step) => step.id))));
      expect(mobile.length, 5);
      expect(desktop.length, 5);
    });

    test('does not start for other roles or when the seen flag is set', () {
      expect(
        shouldStartClassServantTour(role: 'class_servant', hasSeen: false),
        isTrue,
      );
      expect(
        shouldStartClassServantTour(role: 'class_servant', hasSeen: true),
        isFalse,
      );
      expect(
        shouldStartClassServantTour(role: 'stage_leader', hasSeen: false),
        isFalse,
      );
    });
  });
}
