import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/app/ui/role_labels.dart';
import 'package:church_service_management_system/core/auth/servant_role_normalization.dart';
import 'package:church_service_management_system/features/help/help_content.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/features/help/content/tour_copy.dart';

void main() {
  const roles = ['overall_leader','overall_helper','stage_leader','class_leader','class_servant'];
  const bannedRoleNames = [
    'قائد الخدمة',
    'المساعد العام',
    'قائد المرحلة',
    'قائد الفصل',
    'مساعد الخدمة',
    'مسؤول الخدمة',
    'مساعد مسؤول الخدمة',
    'أمين مساعد',
    'أمين مرحلة',
  ];

  test('every role receives shared and role-specific FAQs', () {
    for (final role in roles) {
      final faqs = helpFaqsForRole(role);
      expect(faqs, isNotEmpty, reason: role);
      expect(faqs.any((faq) => faq.id == 'shared-login'), isTrue, reason: role);
      expect(faqs.any((faq) => faq.id == 'shared-sync'), isTrue, reason: role);
      expect(faqs.any((faq) => faq.id == 'shared-role-name'), isTrue, reason: role);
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
        expect(steps.length, inInclusiveRange(5, 8), reason: '$role / mobile=$isMobile');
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

  test('role tour-step registry omits steps for disabled modules', () {
    const registry = ServiceFeatureRegistry([
      ServiceFeatureDescriptor(
        key: 'attendance',
        labelAr: 'الحضور',
        helpFeatureIds: {'attendance'},
      ),
      ServiceFeatureDescriptor(
        key: 'reports',
        labelAr: 'التقارير',
        helpFeatureIds: {'reports'},
      ),
      ServiceFeatureDescriptor(
        key: 'spiritual_notebook',
        labelAr: 'النوتة الروحية',
        helpFeatureIds: {'spiritual_notebook'},
      ),
      ServiceFeatureDescriptor(
        key: 'follow_up',
        labelAr: 'المتابعة',
        helpFeatureIds: {'follow_up'},
      ),
      ServiceFeatureDescriptor(
        key: 'weekly_prep',
        labelAr: 'تحضيري',
        helpFeatureIds: {'weekly_prep'},
      ),
    ]);
    final flags = ServiceFeatureSnapshot(values: {
      'attendance': false,
      'reports': false,
      'spiritual_notebook': false,
      'follow_up': true,
      'weekly_prep': false,
    });

    final steps = tourStepsForRole(
      'overall_leader',
      isMobile: false,
      featureRegistry: registry,
      featureFlags: flags,
    );
    final ids = steps.map((step) => step.id).toSet();

    expect(ids, isNot(contains('attendance')));
    expect(ids, isNot(contains('reports')));
    expect(ids, contains('service-identity'));
    expect(ids, contains('more-menu'));
  });

  test('class leader and class servant content remain isolated', () {
    final classLeaderFaqIds = helpFaqsForRole('class_leader').map((faq) => faq.id).toSet();
    final classServantFaqIds = helpFaqsForRole('class_servant').map((faq) => faq.id).toSet();
    expect(classLeaderFaqIds.where((id) => id.startsWith('cs-')), isEmpty);
    expect(classServantFaqIds.where((id) => id.startsWith('cl-')), isEmpty);
    expect(classLeaderFaqIds.where((id) => id.startsWith('ol-') || id.startsWith('oh-') || id.startsWith('sl-')), isEmpty);
    expect(classLeaderFaqIds, contains('cl-students'));
    expect(classServantFaqIds, contains('cs-students'));

    expect(classLeaderFaqIds, isNot(contains('cl-export')));
    expect(classLeaderFaqIds, isNot(contains('cl-graduation')));

    final classLeaderSteps = tourStepsForRole('class_leader', isMobile: false).map((step) => step.id).toSet();
    final classServantSteps = tourStepsForRole('class_servant', isMobile: false).map((step) => step.id).toSet();
    expect(classLeaderSteps, containsAll({'assigned-class', 'students-overview'}));
    expect(classLeaderSteps, isNot(contains('stages')));
    expect(classLeaderSteps.intersection({'students-shortcut', 'notebook-shortcut'}), isEmpty);
    expect(classLeaderSteps.intersection({'service-settings','service-branding','servants'}), isEmpty);
    expect(classServantSteps.intersection({'service-settings','service-branding','servants'}), isEmpty);
  });

  test('all help and tour copy uses official role names', () {
    for (final role in roles) {
      final texts = <String>[
        for (final faq in helpFaqsForRole(role)) faq.question,
        for (final faq in helpFaqsForRole(role)) faq.answer,
        for (final isMobile in [false, true])
          for (final step in tourStepsForRole(role, isMobile: isMobile)) ...[step.title, step.description],
      ];
      for (final text in texts) {
        for (final banned in bannedRoleNames) {
          expect(text, isNot(contains(banned)), reason: '$role contains "$banned": $text');
        }
      }
    }
    expect(roleDisplayName('overall_leader'), 'أمين الخدمة');
    expect(roleDisplayName('overall_helper'), 'مساعد أمين الخدمة');
    expect(roleDisplayName('stage_leader'), 'أمين المرحلة');
    expect(roleDisplayName('class_leader'), 'أمين الفصل');
    expect(roleDisplayName('class_servant'), 'خادم الفصل');
  });

  test('only confirmed legacy aliases are normalized', () {
    expect(normalizeServantRole('leader'), 'overall_leader');
    expect(normalizeServantRole('helper'), 'overall_helper');
    expect(normalizeServantRole('class_leader'), 'class_leader');
    expect(normalizeServantRole('class_servant'), 'class_servant');
    expect(helpFaqsForRole('leader').map((faq) => faq.id), helpFaqsForRole('overall_leader').map((faq) => faq.id));
    expect(helpFaqsForRole('helper').map((faq) => faq.id), helpFaqsForRole('overall_helper').map((faq) => faq.id));
    expect(tourStepsForRole('leader', isMobile: false).map((step) => step.id), tourStepsForRole('overall_leader', isMobile: false).map((step) => step.id));
    expect(tourStepsForRole('helper', isMobile: false).map((step) => step.id), tourStepsForRole('overall_helper', isMobile: false).map((step) => step.id));
    expect(helpFaqsForRole('class_leader').map((faq) => faq.id), isNot(helpFaqsForRole('class_servant').map((faq) => faq.id)));
    expect(tourStepsForRole('class_leader', isMobile: false), isNotEmpty);
  });
}
