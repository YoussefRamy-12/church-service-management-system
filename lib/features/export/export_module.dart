import '../../core/features/service_feature.dart';

const exportFeature = ServiceFeatureDescriptor(
  key: 'export',
  labelAr: 'تصدير البيانات',
  routePrefixes: {'export'},
  navSegments: {'export'},
  dashboardShortcutIds: {'dashboard_export'},
  helpFeatureIds: {'export'},
  tourScreenIds: {'export'},
  tourTargetIds: {
    'export_scope_selector',
    'export_options',
    'export_action_button',
  },
);

const graduationFeature = ServiceFeatureDescriptor(
  key: 'graduation',
  labelAr: 'التخرج',
  routePrefixes: {'graduation'},
  navSegments: {'graduation'},
  dashboardShortcutIds: {'dashboard_graduation'},
  helpFeatureIds: {'graduation'},
  tourScreenIds: {'graduation'},
  tourTargetIds: {
    'graduation-header',
    'graduation-export-action',
  },
);
