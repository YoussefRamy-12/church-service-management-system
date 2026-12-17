import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every routed screen in lib/app/app.dart has a ScreenTour or is excluded', () {
    final appFile = File('lib/app/app.dart');
    expect(appFile.existsSync(), isTrue, reason: 'lib/app/app.dart must exist');
    final appSource = appFile.readAsStringSync();

    const excludedPaths = <String>{
      '/login',
      '/signup',
      '/forgot-password',
      '/reset-password',
      '/auth/callback',
    };

    // Extract all GoRoute blocks with a path and builder.
    final routeRegex = RegExp(
      r"GoRoute\(\s*path:\s*'([^']+)'",
    );

    final routedScreens = <String, String>{};
    for (final match in routeRegex.allMatches(appSource)) {
      final path = match.group(1)!;
      if (excludedPaths.contains(path)) continue;
      final end = (match.end + 400).clamp(0, appSource.length);
      final body = appSource.substring(match.end, end);
      if (!body.contains('builder:')) continue; // Skip redirect-only routes.

      // Extract the Page / Gate widget class name constructed in builder.
      final widgetMatch = RegExp(
        r'\b([A-Z][A-Za-z0-9_]*(?:Page|SessionGate))\b',
      ).firstMatch(body);
      if (widgetMatch != null) {
        routedScreens[path] = widgetMatch.group(1)!;
      }
    }

    expect(
      routedScreens,
      isNotEmpty,
      reason: 'Expected to find routed screens in lib/app/app.dart',
    );

    // Collect all ScreenTour definitions across lib/.
    final tourFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    final definedScreenIds = <String>{};
    final screenIdRegex = RegExp(r"screenId:\s*'([^']+)'");
    for (final file in tourFiles) {
      final content = file.readAsStringSync();
      if (!content.contains('ScreenTour(')) continue;
      for (final m in screenIdRegex.allMatches(content)) {
        definedScreenIds.add(m.group(1)!);
      }
    }

    // Map each routed screen widget in app.dart to its ScreenTour screenId.
    const screenToTourId = <String, String>{
      'HelpPage': 'help',
      'SystemAdminHomePage': 'system_admin_home',
      'ServantRegistrationRequestsPage': 'servant_registration_requests',
      'SessionGate': 'session_gate',
      'SyncCenterPage': 'sync_center',
      'SyncConflictPage': 'sync_conflicts',
      'ServiceDashboardPage': 'dashboard',
      'StageDashboardPage': 'stage_dashboard',
      'ClassDashboardPage': 'class_dashboard',
      'StudentsPage': 'students',
      'ManualBonusPage': 'bonus_points',
      'FollowUpHubPage': 'follow_up_hub',
      'MeetingListPage': 'attendance_meeting_list',
      'AttendanceClassPickerPage': 'attendance_class_picker',
      'AttendanceSessionPage': 'attendance_session',
      'MeetingSchedulesPage': 'attendance_meeting_schedules',
      'WeeklyPrepPage': 'weekly_prep',
      'SpiritualNotebookPage': 'spiritual_notebook',
      'SpiritualNotebookStudentPage': 'spiritual_notebook_student',
      'ReportsPage': 'reports',
      'ExportPage': 'export',
      'ServantManagementPage': 'servants',
      'ServiceSettingsPage': 'service_settings',
      'StructureSettingsPage': 'structure_settings',
      'ServiceBrandingPage': 'service_branding',
      'SystemSettingsPage': 'system_settings',
      'GlobalSettingsPage': 'account_settings',
    };

    final missing = <String>[];
    for (final entry in routedScreens.entries) {
      final path = entry.key;
      final widgetName = entry.value;
      final tourId = screenToTourId[widgetName];
      if (tourId == null || !definedScreenIds.contains(tourId)) {
        missing.add('$path ($widgetName -> $tourId)');
      }
    }

    expect(
      missing,
      isEmpty,
      reason:
          'The following routed screens in lib/app/app.dart have no ScreenTour '
          'and are not on the exclusion list: ${missing.join(', ')}',
    );
  });
}
