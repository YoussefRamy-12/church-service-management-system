import '../../core/features/service_feature.dart';

const spiritualNotebookFeature = ServiceFeatureDescriptor(
  key: 'spiritual_notebook',
  labelAr: 'النوتة الروحية',
  routePrefixes: {'spiritual-notebook'},
  navSegments: {'spiritual-notebook'},
  dashboardShortcutIds: {'dashboard_notebook'},
  helpFeatureIds: {'spiritual_notebook'},
  tourTargetIds: {
    'dashboard-notebook-shortcut',
    'notebook-roster-tab',
    'notebook-first-student-row',
    'notebook-leaderboard-tab',
    'notebook-leaderboard-inner-tabs',
    'notebook-settings-tab',
    'notebook-student-points-summary',
    'notebook-student-bonus-section',
    'notebook-student-save-action',
  },
);
