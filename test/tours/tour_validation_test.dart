import 'dart:io';

import 'package:church_service_management_system/app/tours/shell_tour.dart';
import 'package:church_service_management_system/features/attendance/presentation/tours/attendance_tours.dart';
import 'package:church_service_management_system/features/auth/presentation/tours/auth_admin_tours.dart';
import 'package:church_service_management_system/features/export/presentation/tours/export_tours.dart';
import 'package:church_service_management_system/features/reports/presentation/tours/reports_tours.dart';
import 'package:church_service_management_system/features/servants/presentation/tours/servants_tours.dart';
import 'package:church_service_management_system/features/service/presentation/tours/service_settings_tours.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/golden_test_helper.dart';
import 'tour_screen_catalog.dart';
import 'tour_validation_harness.dart';
import 'tour_validation_rules.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final violations = <TourViolation>[];

  setUpAll(() async {
    await ensureGoldenTestSetup();
    installMockPlatformChannels();
  });

  test('catalog covers every ScreenTour defined in lib/', () {
    final screenIdsInLib = <String>{};
    final screenIdPattern = RegExp(r"screenId:\s*'([^']+)'");
    final screenIdRefPattern = RegExp(r'screenId:\s*([A-Za-z_]\w*)');
    final constPattern = RegExp(
      r"const\s+(?:String\s+)?([A-Za-z_]\w*)\s*=\s*'([^']+)'",
    );

    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      if (!source.contains('ScreenTour(')) continue;
      for (final m in screenIdPattern.allMatches(source)) {
        screenIdsInLib.add(m.group(1)!);
      }
      final constants = <String, String>{
        for (final m in constPattern.allMatches(source))
          m.group(1)!: m.group(2)!,
      };
      for (final m in screenIdRefPattern.allMatches(source)) {
        final resolved = constants[m.group(1)];
        if (resolved != null) screenIdsInLib.add(resolved);
      }
    }

    final catalogIds = tourScreenCatalog.map((e) => e.screenId).toSet();
    final missing = screenIdsInLib
        .where(
          (id) =>
              !catalogIds.contains(id) && !tourCatalogExclusions.contains(id),
        )
        .toList()
      ..sort();

    expect(
      missing,
      isEmpty,
      reason: 'ScreenTours missing from tourScreenCatalog: ${missing.join(', ')}',
    );
  });

  test('V6 role gating and non-routed tour text rules', () {
    validateRoleGates(
      out: violations,
      serviceSettingsTour: serviceSettingsTour,
      exportTour: exportTour,
      graduationTour: graduationTour,
      servantsTourForRole: servantsTourForRole,
      structureSettingsTour: structureSettingsTour,
      meetingSchedulesTour: meetingSchedulesTour,
      reportsTour: reportsTour,
      systemAdminHomeTour: systemAdminHomeTour,
      servantRegistrationRequestsTour: servantRegistrationRequestsTour,
      spiritualNotebookSettingsTour: spiritualNotebookSettingsTour,
    );

    for (final step in shellTour.steps) {
      validateStaticStepText(
        screen: shellTour.screenId,
        role: '*',
        config: coreTourValidationConfigs.first,
        tour: shellTour,
        step: step,
        out: violations,
      );
    }
    for (final step in spiritualNotebookSettingsTour.steps) {
      validateStaticStepText(
        screen: spiritualNotebookSettingsTour.screenId,
        role: 'overall_leader',
        config: coreTourValidationConfigs.first,
        tour: spiritualNotebookSettingsTour,
        step: step,
        out: violations,
      );
    }
  });

  for (final entry in tourScreenCatalog) {
    for (final role in entry.eligibleRoles) {
      testWidgets(
        'validate tour ${entry.screenId} [$role]',
        (tester) async {
          for (var i = 0; i < coreTourValidationConfigs.length; i++) {
            final config = coreTourValidationConfigs[i];
            await validateScreenTourRun(
              tester: tester,
              entry: entry,
              role: role,
              config: config,
              violations: violations,
              runEscapeChecks: i == 0,
            );
          }
        },
        timeout: const Timeout(Duration(seconds: 60)),
      );
    }
  }

  test('all tour validation rules pass with zero violations', () {
    final active = violations.where((v) => !isAllowlistedViolation(v)).toList();
    final report = formatViolationReport(violations);
    debugPrint(report);
    expect(active, isEmpty, reason: report);
  });
}
