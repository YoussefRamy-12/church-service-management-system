import '../../core/features/service_feature.dart';

const attendanceFeature = ServiceFeatureDescriptor(
  key: 'attendance',
  labelAr: 'الحضور',
  routePrefixes: {'attendance', 'settings/meetings'},
  navSegments: {'attendance'},
  dashboardShortcutIds: {'dashboard_attendance'},
  helpFeatureIds: {'attendance', 'meeting_management'},
  tourTargetIds: {
    'attendance-meeting-list',
    'attendance-first-meeting-card',
    'attendance-refresh-meetings-button',
    'attendance-create-meeting-button',
    'attendance-class-list',
    'attendance-first-class-tile',
    'attendance-refresh-stages-button',
    'attendance-session-header',
    'attendance-search-filter-bar',
    'attendance-first-student-check-in',
    'attendance-bottom-review-qr-buttons',
    'attendance-qr-scanner-reticle',
    'attendance-qr-manual-search-button',
    'attendance-qr-camera-switch-button',
    'attendance-add-schedule-button',
    'attendance-first-schedule-row',
    'attendance-refresh-schedules-button',
  },
);
