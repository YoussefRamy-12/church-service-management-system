import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every ScreenTour has a live TourScreenHost launch point or explicit exclusion', () {
    final definitions = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

    final screenIds = <String>{};
    final screenIdPattern = RegExp(r"screenId:\s*'([^']+)'");
    final screenIdReferencePattern = RegExp(r"screenId:\s*([A-Za-z_]\w*)");
    final constantPattern = RegExp(
      r"const\s+(?:String\s+)?([A-Za-z_]\w*)\s*=\s*'([^']+)'",
    );
    for (final file in definitions) {
      final source = file.readAsStringSync();
      if (!source.contains('ScreenTour(')) continue;
      screenIds.addAll(
        screenIdPattern.allMatches(source).map((match) => match.group(1)!),
      );
      final constants = <String, String>{
        for (final match in constantPattern.allMatches(source))
          match.group(1)!: match.group(2)!,
      };
      for (final match in screenIdReferencePattern.allMatches(source)) {
        final resolved = constants[match.group(1)];
        if (resolved != null) screenIds.add(resolved);
      }
    }

    // A launch marker must be in the file that actually hosts the screen.
    // AppShell owns most service-route hosts. Dashboard and students use
    // page-owned AUTO launchers because they wait for page-specific data targets.
    const launchSites = <String, (String, String, bool)>{
      'dashboard': (
        'lib/features/service/presentation/service_dashboard_page.dart',
        '_startDashboardTourWhenReady',
        false,
      ),
      'students': (
        'lib/features/students/presentation/students_page.dart',
        '_startStudentsTourWhenReady',
        false,
      ),
      'stage_dashboard': (
        'lib/app/app_shell.dart',
        'stageDashboardTour',
        true,
      ),
      'class_dashboard': (
        'lib/app/app_shell.dart',
        'classDashboardTour',
        true,
      ),
      'attendance_meeting_list': (
        'lib/app/app_shell.dart',
        'meetingListTour',
        true,
      ),
      'attendance_class_picker': (
        'lib/app/app_shell.dart',
        'attendanceClassPickerTour',
        true,
      ),
      'attendance_session': (
        'lib/app/app_shell.dart',
        'attendanceSessionTour',
        true,
      ),
      'attendance_meeting_schedules': (
        'lib/app/app_shell.dart',
        'meetingSchedulesTour',
        true,
      ),
      'attendance_qr_scan': (
        'lib/features/attendance/presentation/qr_scan_page.dart',
        'tour: qrScanTour',
        true,
      ),
      'follow_up_hub': (
        'lib/app/app_shell.dart',
        'followUpHubTour',
        true,
      ),
      'follow_up_create': (
        'lib/features/follow_up/presentation/pages/create_follow_up_case_page.dart',
        'tour: createFollowUpCaseTour',
        true,
      ),
      'follow_up_details': (
        'lib/features/follow_up/presentation/pages/follow_up_case_details_page.dart',
        'tour: followUpCaseDetailsTour',
        true,
      ),
      'bonus_points': (
        'lib/app/app_shell.dart',
        'bonusPointsTourForRole(role)',
        true,
      ),
      'spiritual_notebook': (
        'lib/app/app_shell.dart',
        'spiritualNotebookTour',
        true,
      ),
      'spiritual_notebook_student': (
        'lib/app/app_shell.dart',
        'spiritualNotebookStudentTour',
        true,
      ),
      'weekly_prep': (
        'lib/app/app_shell.dart',
        'weeklyPrepTour',
        true,
      ),
      'reports': (
        'lib/app/app_shell.dart',
        'reportsTour',
        true,
      ),
      'servants': (
        'lib/app/app_shell.dart',
        'servantsTourForRole(role)',
        true,
      ),
      'export': (
        'lib/app/app_shell.dart',
        'tour: exportTour',
        true,
      ),
      'graduation': (
        'lib/app/app_shell.dart',
        'tour: graduationTour',
        true,
      ),
      'service_settings': (
        'lib/app/app_shell.dart',
        'serviceSettingsTour',
        true,
      ),
      'structure_settings': (
        'lib/app/app_shell.dart',
        'structureSettingsTour',
        true,
      ),
      'service_branding': (
        'lib/app/app_shell.dart',
        'serviceBrandingTour',
        true,
      ),
      'system_settings': (
        'lib/app/app_shell.dart',
        'systemSettingsTour',
        true,
      ),
      'account_settings': (
        'lib/app/app_shell.dart',
        'accountSettingsTour',
        true,
      ),
      'help': (
        'lib/app/app_shell.dart',
        'helpTour',
        true,
      ),
      'session_gate': (
        'lib/app/app.dart',
        'tour: sessionGateTour',
        true,
      ),
      'system_admin_home': (
        'lib/app/app.dart',
        'tour: systemAdminHomeTour',
        true,
      ),
      'servant_registration_requests': (
        'lib/app/app.dart',
        'tour: servantRegistrationRequestsTour',
        true,
      ),
      'sync_center': (
        'lib/app/app.dart',
        'tour: syncCenterTour',
        true,
      ),
      'sync_conflicts': (
        'lib/app/app.dart',
        'tour: syncConflictTour',
        true,
      ),
      'class_students': (
        'lib/features/students/presentation/class_students_page.dart',
        'StudentsTours.classStudentsTour()',
        true,
      ),
      'add_student': (
        'lib/features/students/presentation/add_student_page.dart',
        'StudentsTours.addStudentTour()',
        true,
      ),
      'student_details': (
        'lib/features/students/presentation/student_details_page.dart',
        'StudentsTours.studentDetailsTour(',
        true,
      ),
      'import_students_excel': (
        'lib/features/students/presentation/import_students_excel_page.dart',
        'StudentsTours.importStudentsExcelTour(',
        true,
      ),
    };

    const explicitExclusions = <String, String>{
      'shell': 'AppShell navigation chrome is not a routed screen; it is intentionally not launched as a separate tour to avoid stacking a shell tour over each page tour.',
      'spiritual_notebook_settings': 'A role-gated subsection of SpiritualNotebookPage; the main notebook tour already includes its settings target.',
    };

    final missing = screenIds
        .where(
          (id) =>
              !launchSites.containsKey(id) &&
              !explicitExclusions.containsKey(id),
        )
        .toList()
      ..sort();

    expect(
      missing,
      isEmpty,
      reason: 'ScreenTours without a launch point: ${missing.join(', ')}',
    );

    for (final entry in launchSites.entries) {
      expect(
        screenIds,
        contains(entry.key),
        reason: 'Launch mapping ${entry.key} has no ScreenTour definition.',
      );
      final file = File(entry.value.$1);
      expect(file.existsSync(), isTrue, reason: 'Missing ${entry.value.$1}');
      final source = file.readAsStringSync();
      expect(
        source,
        contains(entry.value.$2),
        reason: '${entry.key} launch marker is no longer present.',
      );
      if (entry.value.$3) {
        expect(
          source,
          contains('TourScreenHost('),
          reason: '${entry.key} must be hosted by TourScreenHost.',
        );
      } else {
        expect(
          source,
          contains('runtime.registerScreen('),
          reason: '${entry.key} must register its page-owned launch point.',
        );
        expect(
          source,
          contains('runtime.start('),
          reason: '${entry.key} must start through TourRuntime.',
        );
      }
    }

    expect(explicitExclusions.values.every((reason) => reason.isNotEmpty), isTrue);
  });
}
