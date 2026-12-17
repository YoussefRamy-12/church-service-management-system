import '../../../core/features/service_feature.dart';
import '../../../core/auth/servant_role_normalization.dart';

const sharedFeatureIds = <String>{'login','switch_service','offline','sync','language_rtl','account_settings','help_center','bonus_points'};
const roleFeatureRegistry = <String, Set<String>>{
  'overall_leader': {'dashboard','stage_dashboard','class_dashboard','structure','students','attendance','meeting_management','follow_up','spiritual_notebook','reports','weekly_prep','servants','export','graduation','service_settings','branding',...sharedFeatureIds},
  'overall_helper': {'dashboard','stage_dashboard','class_dashboard','structure','students','attendance','follow_up','spiritual_notebook','reports','weekly_prep','servants','export','graduation','branding',...sharedFeatureIds},
  'stage_leader': {'dashboard','stage_dashboard','class_dashboard','servants','students','attendance','follow_up','spiritual_notebook','reports','weekly_prep','export','graduation','stage_scope',...sharedFeatureIds},
  'class_leader': {'dashboard','stage_dashboard','class_dashboard','students','attendance','follow_up','spiritual_notebook','reports','weekly_prep','servants_read','class_scope',...sharedFeatureIds},
  'class_servant': {'dashboard','class_dashboard','students','attendance','follow_up','spiritual_notebook','reports','weekly_prep','export','graduation','class_scope',...sharedFeatureIds},
};

const roleTourStepFeatureRegistry = <String, Map<String,String>>{
  'class_servant': {'assigned-class':'dashboard','attendance':'attendance','students-overview':'students','students-shortcut':'students','notebook-shortcut':'spiritual_notebook'},
  'class_leader': {'service-identity':'dashboard','assigned-class':'dashboard','students-overview':'students','attendance':'attendance','student-metrics':'students','follow-up':'follow_up','notebook':'spiritual_notebook','quick-actions':'dashboard','more-menu':'dashboard'},
  'overall_leader': {'service-identity':'dashboard','attendance':'attendance','student-metrics':'students','stages':'stage_dashboard','quick-actions':'dashboard','more-menu':'dashboard','reports':'reports','servants':'servants','service-settings':'service_settings','service-branding':'branding'},
  'overall_helper': {'service-identity':'dashboard','attendance':'attendance','student-metrics':'students','stages':'stage_dashboard','quick-actions':'dashboard','more-menu':'dashboard','reports':'reports','servants':'servants','service-branding':'branding'},
  'stage_leader': {'service-identity':'dashboard','attendance':'attendance','student-metrics':'students','stages':'stage_dashboard','follow-up':'follow_up','more-menu':'weekly_prep','notebook':'spiritual_notebook'},
};

/// Role feature IDs that remain visible after service module filtering.
Set<String> visibleHelpFeatureIdsForRole(
  String? role,
  ServiceFeatureRegistry registry,
  ServiceFeatureSnapshot? flags,
) {
  final canonicalRole = role == null ? '' : normalizeServantRole(role);
  final roleIds = roleFeatureRegistry[canonicalRole] ?? sharedFeatureIds;
  return {
    for (final id in roleIds)
      if (_helpFeatureIsEnabled(id, registry, flags)) id,
  };
}

bool _helpFeatureIsEnabled(
  String featureId,
  ServiceFeatureRegistry registry,
  ServiceFeatureSnapshot? flags,
) {
  if (flags == null) return true;
  final moduleKey = registry.featureForHelpFeature(featureId);
  return moduleKey == null || flags.isEnabled(moduleKey, registry);
}
