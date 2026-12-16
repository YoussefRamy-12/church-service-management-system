import '../../core/features/service_feature.dart';

const followUpFeature = ServiceFeatureDescriptor(
  key: 'follow_up',
  labelAr: 'المتابعة',
  routePrefixes: {'follow-up'},
  navSegments: {'follow-up'},
  dashboardShortcutIds: {'dashboard_follow_up'},
  helpFeatureIds: {'follow_up'},
  tourScreenIds: {
    'follow_up_hub',
    'follow_up_create',
    'follow_up_details',
  },
  tourTargetIds: {
    'student_tab_follow_up',
    'dashboard-follow-up-shortcut',
    'follow_up_hub_tabs',
    'follow_up_hub_filter',
    'follow_up_hub_first_card',
    'follow_up_create_student',
    'follow_up_create_priority',
    'follow_up_create_assign_servants',
    'follow_up_create_submit',
    'follow_up_details_status',
    'follow_up_details_servants',
    'follow_up_details_timeline',
  },
);
