import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/auth/domain/servant_role_normalization.dart';
import 'package:church_service_management_system/features/help/help_content.dart';
import 'package:church_service_management_system/features/help/content/help_feature_registry.dart';
import 'package:church_service_management_system/features/help/content/tour_copy.dart';
import 'package:church_service_management_system/features/onboarding/tour_controller.dart';
void main() {
  const roles = ['overall_leader','overall_helper','stage_leader','class_servant'];
  test('every role has shared and role-specific FAQs', () {
    for (final role in roles) {
      final faqs = helpFaqsForRole(role);
      expect(faqs, isNotEmpty, reason: role);
      expect(faqs.any((faq) => faq.id == 'shared-login'), isTrue, reason: role);
      expect(faqs.any((faq) => !faq.id.startsWith('shared-')), isTrue, reason: role);
    }
  });
  test('every registered feature has at least one FAQ for its role', () {
    for (final role in roles) {
      final documented = helpFaqsForRole(role).map((faq) => faq.featureId).toSet();
      final missing = roleFeatureRegistry[role]!.difference(documented);
      expect(missing, isEmpty, reason: '$role missing FAQ coverage: $missing');
    }
  });
  test('FAQ and tour content never describe a feature outside role access', () {
    for (final role in roles) {
      final allowed = roleFeatureRegistry[role]!;
      for (final faq in helpFaqsForRole(role)) {
        expect(allowed, contains(faq.featureId), reason: '$role / ${faq.id}');
      }
      for (final isMobile in [false, true]) {
        final steps = tourStepsForRole(role, isMobile: isMobile);
        final stepFeatures = roleTourStepFeatureRegistry[role]!;
        expect(stepFeatures.keys, containsAll(steps.map((step) => step.id)), reason: '$role / mobile=$isMobile');
        for (final step in steps) {
          final featureId = stepFeatures[step.id]!;
          expect(allowed, contains(featureId), reason: '$role / ${step.id}');
          final copy = helpTourCopyFor(role, step.id);
          expect(copy.title, isNotEmpty);
          expect(copy.description, isNotEmpty);
        }
      }
    }
  });
  test('confirmed legacy aliases normalize and select canonical help and tours', () {
    expect(normalizeServantRole('leader'), 'overall_leader');
    expect(normalizeServantRole('helper'), 'overall_helper');
    expect(normalizeServantRole('overall_leader'), 'overall_leader');
    expect(normalizeServantRole('overall_helper'), 'overall_helper');
    expect(normalizeServantRole('class_leader'), 'class_leader');
    expect(normalizeServantRole('stage_leader'), 'stage_leader');
    expect(helpFaqsForRole('leader').map((faq) => faq.id), helpFaqsForRole('overall_leader').map((faq) => faq.id));
    expect(helpFaqsForRole('helper').map((faq) => faq.id), helpFaqsForRole('overall_helper').map((faq) => faq.id));
    expect(tourStepsForRole('leader', isMobile: false).map((step) => step.id), tourStepsForRole('overall_leader', isMobile: false).map((step) => step.id));
    expect(tourStepsForRole('helper', isMobile: false).map((step) => step.id), tourStepsForRole('overall_helper', isMobile: false).map((step) => step.id));
  });
}
