import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/features/service_feature.dart';
import '../../core/auth/servant_role_normalization.dart';
import '../auth/presentation/auth_providers.dart';
import 'content/role_content.dart';
import 'content/shared.dart';
import 'content/help_feature_registry.dart';
import 'content/tour_copy.dart';

export 'content/shared.dart' show HelpFaq;
export 'content/help_feature_registry.dart';

List<HelpFaq> helpFaqsForRole(String? role) =>
    faqsForCanonicalRole(role == null ? null : normalizeServantRole(role));

final helpFaqs = faqsForCanonicalRole(null);

/// Lightweight help-center representation of a role-specific dashboard tour step.
class HelpTourStep {
  const HelpTourStep({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;
}

/// Returns the tour copy that is relevant to [role] and the requested layout.
List<HelpTourStep> tourStepsForRole(
  String? role, {
  required bool isMobile,
  ServiceFeatureRegistry? featureRegistry,
  ServiceFeatureSnapshot? featureFlags,
}) {
  if (role == null) return const [];

  final canonicalRole = normalizeServantRole(role);
  final stepIds = switch (canonicalRole) {
    'overall_leader' => isMobile
        ? const ['service-identity', 'attendance', 'student-metrics', 'stages', 'quick-actions', 'more-menu']
        : const ['service-identity', 'attendance', 'student-metrics', 'stages', 'reports', 'servants', 'service-settings', 'service-branding'],
    'overall_helper' => isMobile
        ? const ['service-identity', 'attendance', 'student-metrics', 'stages', 'quick-actions', 'more-menu']
        : const ['service-identity', 'attendance', 'student-metrics', 'stages', 'reports', 'servants', 'service-branding'],
    'stage_leader' => isMobile
        ? const ['service-identity', 'attendance', 'student-metrics', 'stages', 'follow-up', 'more-menu']
        : const ['service-identity', 'attendance', 'student-metrics', 'stages', 'follow-up', 'notebook'],
    'class_leader' => isMobile
        ? const ['assigned-class', 'students-overview', 'attendance', 'follow-up', 'notebook', 'more-menu']
        : const ['assigned-class', 'students-overview', 'attendance', 'student-metrics', 'follow-up', 'notebook', 'quick-actions', 'more-menu'],
    'class_servant' => isMobile
        ? const ['assigned-class', 'attendance', 'students-overview', 'students-shortcut', 'notebook-shortcut']
        : const ['assigned-class', 'students-overview', 'attendance', 'students-shortcut', 'notebook-shortcut'],
    _ => const <String>[],
  };

  final registeredSteps = roleTourStepFeatureRegistry[canonicalRole];
  if (registeredSteps == null) return const [];

  return [
    for (final id in stepIds)
      if (registeredSteps.containsKey(id))
        if (_roleTourStepIsEnabled(
          registeredSteps[id]!,
          featureRegistry,
          featureFlags,
        ))
          HelpTourStep(
            id: id,
            title: helpTourCopyFor(canonicalRole, id).title,
            description: helpTourCopyFor(canonicalRole, id).description,
          ),
  ];
}


bool _roleTourStepIsEnabled(
  String featureId,
  ServiceFeatureRegistry? registry,
  ServiceFeatureSnapshot? flags,
) {
  if (registry == null || flags == null) return true;
  final moduleKey = registry.featureForHelpFeature(featureId);
  return moduleKey == null || flags.isEnabled(moduleKey, registry);
}

String normalizeHelpSearch(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ئ', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ة', 'ه')
    .toLowerCase()
    .trim();

final helpFaqsProvider = Provider<List<HelpFaq>>((ref) {
  if (!ref.exists(currentServantProfileProvider)) {
    return helpFaqsForRole(null);
  }
  final profile = ref.watch(currentServantProfileProvider).asData?.value;
  return helpFaqsForRole(profile?.role);
});
