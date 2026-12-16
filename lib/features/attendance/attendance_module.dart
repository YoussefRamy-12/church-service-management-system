import '../../core/features/service_feature.dart';

const attendanceFeature = ServiceFeatureDescriptor(
  key: 'attendance',
  labelAr: 'الحضور',
  routePrefixes: {'attendance', 'settings/meetings'},
  navSegments: {'attendance'},
  dashboardShortcutIds: {'dashboard_attendance'},
  helpFeatureIds: {'attendance', 'meeting_management'},
  tourTargetIds: {
    'attendance-session-header',
    'attendance-session-list',
    'attendance-class-picker',
    'meeting-list',
    'meeting-schedules',
  },
);
