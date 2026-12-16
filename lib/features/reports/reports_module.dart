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
  tourScreenIds: {'reports'},
  tourTargetIds: {
    'dashboard-reports-shortcut',
    'reports_tabs',
    'reports_filter_bar',
    'reports_summary_cards',
    'reports_export_button',
    'student_analytics_detail_summary',
  },
);
