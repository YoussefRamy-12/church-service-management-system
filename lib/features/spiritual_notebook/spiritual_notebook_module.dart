import '../../core/features/service_feature.dart';

const spiritualNotebookFeature = ServiceFeatureDescriptor(
  key: 'spiritual_notebook',
  labelAr: 'النوتة الروحية',
  routePrefixes: {'spiritual-notebook'},
  navSegments: {'spiritual-notebook'},
  dashboardShortcutIds: {'dashboard_notebook'},
  helpFeatureIds: {'spiritual_notebook'},
  tourTargetIds: {
    'notebook-shortcut',
    'dashboard-notebook-shortcut',
    'spiritual-notebook-header',
    'spiritual-notebook-students',
    'spiritual-notebook-student-header',
  },
);
