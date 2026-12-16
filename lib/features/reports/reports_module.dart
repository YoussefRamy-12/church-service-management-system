import '../../core/features/service_feature.dart';

const reportsFeature = ServiceFeatureDescriptor(
  key: 'reports',
  labelAr: 'التقارير',
  requiresAny: [
    {'attendance'},
  ],
  routePrefixes: {'reports'},
  navSegments: {'reports'},
  dashboardShortcutIds: {'dashboard_reports'},
  helpFeatureIds: {'reports'},
  tourTargetIds: {
    'dashboard-reports-shortcut',
    'reports-summary',
    'reports-filters',
    'reports-content',
  },
);
