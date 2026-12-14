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
      const key = 'onboarding_seen_overall_leader_v1';
      expect(await tracking.hasSeen(key), isFalse);
      await tracking.markSeen(key);
      expect(await tracking.hasSeen(key), isTrue);
    });

    test('seen flags are independent for all five roles', () async {
      final tracking = OnboardingSeenTracking();
      const roles = ['overall_leader','overall_helper','stage_leader','class_leader','class_servant'];
      final keys = roles.map(onboardingSeenKeyForRole).toList();
      for (final key in keys) {
        await tracking.markSeen(key);
      }
      expect(onboardingSeenKeyForRole('class_leader'), 'onboarding_seen_class_leader_v1');

      await tracking.clearSeen(onboardingSeenKeyForRole('class_leader'));

      for (final role in roles) {
        expect(
          await tracking.hasSeen(onboardingSeenKeyForRole(role)),
          role != 'class_leader',
          reason: 'Only $role flag should reflect its own clear operation',
        );
      }
    });

    test('replay clears only the selected role flag', () async {
      final tracking = OnboardingSeenTracking();
      const leaderKey = 'onboarding_seen_overall_leader_v1';
      const helperKey = 'onboarding_seen_overall_helper_v1';
      await tracking.markSeen(leaderKey);
      await tracking.markSeen(helperKey);
      await tracking.clearSeen(leaderKey);
      expect(await tracking.hasSeen(leaderKey), isFalse);
      expect(await tracking.hasSeen(helperKey), isTrue);
    });
  });

  group('Onboarding tour selection', () {
    const roles = ['class_servant','class_leader','overall_leader','overall_helper','stage_leader'];

    test('selects a 5-8 step tour for each supported role and layout', () {
      for (final role in roles) {
        final mobile = tourStepsForRole(role, isMobile: true);
        final desktop = tourStepsForRole(role, isMobile: false);
        expect(mobile, isNotEmpty, reason: role);
        expect(desktop, isNotEmpty, reason: role);
        expect(mobile.length, inInclusiveRange(5, 8), reason: '$role mobile');
        expect(desktop.length, inInclusiveRange(5, 8), reason: '$role desktop');
        expect(hasOnboardingTourForRole(role), isTrue, reason: role);
      }
      expect(tourStepsForRole(null, isMobile: false), isEmpty);
      expect(tourStepsForRole('system_admin', isMobile: true), isEmpty);
    });

    test('selects role-specific features without leaking restricted screens', () {
      final classServant = tourStepsForRole('class_servant', isMobile: false).map((step) => step.id).toSet();
      final classLeader = tourStepsForRole('class_leader', isMobile: false).map((step) => step.id).toSet();
      final leader = tourStepsForRole('overall_leader', isMobile: false).map((step) => step.id).toSet();
      final helper = tourStepsForRole('overall_helper', isMobile: false).map((step) => step.id).toSet();
      final stageLeader = tourStepsForRole('stage_leader', isMobile: false).map((step) => step.id).toSet();

      expect(classServant, containsAll(['assigned-class','students-overview']));
      expect(classLeader, containsAll(['stages','attendance','follow-up','notebook']));
      expect(classLeader.intersection({'assigned-class','students-overview','students-shortcut','notebook-shortcut'}), isEmpty);
      expect(classLeader.intersection({'service-settings','service-branding','servants'}), isEmpty);
      expect(leader, containsAll(['service-settings','service-branding','servants']));
      expect(helper, contains('service-branding'));
      expect(helper, isNot(contains('service-settings')));
      expect(stageLeader, containsAll(['stages','follow-up']));
      expect(stageLeader, isNot(contains('servants')));
      expect(stageLeader, isNot(contains('service-settings')));
      expect(stageLeader, isNot(contains('service-branding')));
    });

    test('mobile and desktop sequences are intentionally distinct', () {
      for (final role in roles) {
        final mobile = tourStepsForRole(role, isMobile: true).map((step) => step.id);
        final desktop = tourStepsForRole(role, isMobile: false).map((step) => step.id);
        expect(mobile, isNot(equals(desktop)), reason: role);
      }
    });

    test('role changes get a first-run tour independently', () {
      for (final role in roles) {
        expect(shouldStartTourForRole(role: role, hasSeen: false), isTrue, reason: role);
      }
      expect(shouldStartTourForRole(role: 'class_leader', hasSeen: true), isFalse);
      expect(shouldStartTourForRole(role: 'system_admin', hasSeen: false), isFalse);
    });
  });
}
