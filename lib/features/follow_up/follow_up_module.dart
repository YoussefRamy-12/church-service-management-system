import '../../core/features/service_feature.dart';

const followUpFeature = ServiceFeatureDescriptor(
  key: 'follow_up',
  labelAr: 'المتابعة',
  routePrefixes: {'follow-up'},
  navSegments: {'follow-up'},
  dashboardShortcutIds: {'dashboard_follow_up'},
  helpFeatureIds: {'follow_up'},
  tourTargetIds: {
    'dashboard-follow-up-shortcut',
    'follow-up-hub-header',
    'follow-up-list',
    'follow-up-filters',
  },
);
