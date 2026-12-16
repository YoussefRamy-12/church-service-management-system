import '../../core/features/service_feature.dart';

const weeklyPrepFeature = ServiceFeatureDescriptor(
  key: 'weekly_prep',
  labelAr: 'تحضيري',
  routePrefixes: {'prep'},
  navSegments: {'prep'},
  dashboardShortcutIds: {'dashboard_weekly_prep'},
  helpFeatureIds: {'weekly_prep'},
  tourTargetIds: {
    'weekly-prep-header',
    'weekly-prep-lessons',
    'weekly-prep-review',
  },
);
