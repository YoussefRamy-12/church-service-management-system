import '../../core/features/service_feature.dart';

const weeklyPrepFeature = ServiceFeatureDescriptor(
  key: 'weekly_prep',
  labelAr: 'تحضيري',
  routePrefixes: {'prep'},
  navSegments: {'prep'},
  dashboardShortcutIds: {'dashboard_weekly_prep'},
  helpFeatureIds: {'weekly_prep'},
  tourScreenIds: {'weekly_prep'},
  tourTargetIds: {
    'weekly_prep_view_switcher',
    'weekly_prep_lesson_card',
    'weekly_prep_checklist',
    'weekly_prep_leadership_review',
    'weekly_prep_refresh_button',
  },
);
