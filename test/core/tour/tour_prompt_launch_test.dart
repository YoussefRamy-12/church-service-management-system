import 'package:church_service_management_system/core/sync/sync_tours.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/attendance/presentation/tours/attendance_tours.dart';
import 'package:church_service_management_system/features/auth/presentation/tours/auth_admin_tours.dart';
import 'package:church_service_management_system/features/export/presentation/tours/export_tours.dart';
import 'package:church_service_management_system/features/follow_up/presentation/tours/follow_up_tours.dart';
import 'package:church_service_management_system/features/help/tours/help_tour.dart';
import 'package:church_service_management_system/features/servants/presentation/tours/servants_tours.dart';
import 'package:church_service_management_system/features/service/presentation/tours/dashboard_tours.dart';
import 'package:church_service_management_system/features/service/presentation/tours/service_settings_tours.dart';
import 'package:church_service_management_system/features/settings/presentation/tours/account_settings_tour.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import 'package:church_service_management_system/features/students/presentation/tours/students_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PromptTourCase {
  _PromptTourCase(this.name, this.tour, this.role);

  final String name;
  final ScreenTour tour;
  final String role;
}

final _promptCases = <_PromptTourCase>[
  _PromptTourCase('stage dashboard', stageDashboardTour, 'stage_leader'),
  _PromptTourCase('class dashboard', classDashboardTour, 'class_leader'),
  _PromptTourCase('attendance class picker', attendanceClassPickerTour, 'class_servant'),
  _PromptTourCase('attendance session', attendanceSessionTour, 'class_servant'),
  _PromptTourCase('QR scan', qrScanTour, 'class_servant'),
  _PromptTourCase('meeting schedules', meetingSchedulesTour, 'overall_leader'),
  _PromptTourCase('session gate', sessionGateTour, 'overall_leader'),
  _PromptTourCase('system admin home', systemAdminHomeTour, 'super_admin'),
  _PromptTourCase('servant registrations', servantRegistrationRequestsTour, 'super_admin'),
  _PromptTourCase('export', exportTour, 'overall_leader'),
  _PromptTourCase('graduation', graduationTour, 'overall_leader'),
  _PromptTourCase('create follow-up case', createFollowUpCaseTour, 'overall_leader'),
  _PromptTourCase('follow-up case details', followUpCaseDetailsTour, 'overall_leader'),
  _PromptTourCase('help center', helpTour, 'class_servant'),
  _PromptTourCase('servants read-only for class leader', servantsTourForRole('class_leader'), 'class_leader'),
  _PromptTourCase('servants management for overall helper', servantsTourForRole('overall_helper'), 'overall_helper'),
  _PromptTourCase('servants management for super admin', servantsTourForRole('super_admin'), 'super_admin'),
  _PromptTourCase('service settings', serviceSettingsTour, 'overall_leader'),
  _PromptTourCase('service settings for super admin', serviceSettingsTour, 'super_admin'),
  _PromptTourCase('structure settings', structureSettingsTour, 'overall_leader'),
  _PromptTourCase('service branding', serviceBrandingTour, 'overall_leader'),
  _PromptTourCase('structure settings for overall helper', structureSettingsTour, 'overall_helper'),
  _PromptTourCase('system settings', systemSettingsTour, 'class_servant'),
  _PromptTourCase('account settings', accountSettingsTour, 'class_servant'),
  _PromptTourCase('student notebook', spiritualNotebookStudentTour, 'class_servant'),
  _PromptTourCase('class students', StudentsTours.classStudentsTour(), 'class_servant'),
  _PromptTourCase('add student', StudentsTours.addStudentTour(), 'overall_leader'),
  _PromptTourCase('student details without edit permission', StudentsTours.studentDetailsTour(canEdit: false), 'class_servant'),
  _PromptTourCase('student details with approve permission', StudentsTours.studentDetailsTour(canEdit: false, canApprove: true), 'overall_leader'),
  _PromptTourCase('Excel import', StudentsTours.importStudentsExcelTour(), 'overall_leader'),
  _PromptTourCase('sync center', syncCenterTour, 'class_servant'),
  _PromptTourCase('sync conflicts', syncConflictTour, 'class_servant'),
].where((item) => item.tour.rolePredicate?.call(item.role) ?? true).toList();

Widget _host(
  _PromptTourCase testCase, {
  required ValueChanged<TourRuntime?> onRuntime,
}) {
  return MaterialApp(
    home: TourRuntimeScope(
      child: Builder(
        builder: (context) {
          onRuntime(TourRuntimeScope.maybeOf(context));
          return TourScreenHost(
            tour: testCase.tour,
            role: testCase.role,
            mode: TourLaunchMode.prompt,
            child: Scaffold(
              body: Column(
                children: [
                  for (final step in testCase.tour.steps)
                    TourTarget(
                      id: step.targetId,
                      child: SizedBox(height: 48, child: Text(step.targetId)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final testCase in _promptCases) {
    testWidgets(
      'PROMPT ${testCase.name} is shown and starts manually with auto tours disabled',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          TourPreferences.autoToursEnabledKey: false,
        });
        TourRuntime? runtime;

        await tester.pumpWidget(
          _host(testCase, onRuntime: (value) => runtime = value),
        );
        await tester.pumpAndSettle();

        expect(find.text('ابدأ جولة سريعة'), findsOneWidget);
        await tester.tap(find.text('ابدأ جولة سريعة'));
        await tester.pumpAndSettle();

        expect(runtime, isNotNull);
        expect(runtime!.runner.isRunning, isTrue);
        expect(
          runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
          isTrue,
        );

        await tester.tap(find.text('تخطي الجولة'));
        await tester.pumpAndSettle();
        expect(find.text('ابدأ جولة سريعة'), findsNothing);
      },
    );
  }

  for (final testCase in _promptCases) {
    testWidgets(
      'PROMPT current-screen help menu replays ${testCase.name} with auto tours disabled',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          TourPreferences.autoToursEnabledKey: false,
        });
        TourRuntime? runtime;

        await tester.pumpWidget(
          _host(testCase, onRuntime: (value) => runtime = value),
        );
        await tester.pumpAndSettle();
        expect(find.text('ابدأ جولة سريعة'), findsOneWidget);

        await tester.tap(find.byTooltip('المساعدة'));
        await tester.pumpAndSettle();
        expect(find.text('جولة هذه الشاشة'), findsOneWidget);
        expect(find.text('مركز المساعدة'), findsOneWidget);

        await tester.tap(find.text('جولة هذه الشاشة'));
        await tester.pumpAndSettle();

        expect(runtime!.runner.isRunning, isTrue);
        expect(find.text('ابدأ جولة سريعة'), findsNothing);
        expect(
          runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
          isTrue,
        );

        await tester.tap(find.text('تخطي الجولة'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          _host(testCase, onRuntime: (value) => runtime = value),
        );
        await tester.pumpAndSettle();
        expect(find.text('ابدأ جولة سريعة'), findsNothing);
      },
    );
  }

  testWidgets('dismissing a PROMPT is remembered on the next visit', (tester) async {
    final testCase = _promptCases.first;
    SharedPreferences.setMockInitialValues({
      TourPreferences.autoToursEnabledKey: false,
    });
    TourRuntime? runtime;

    await tester.pumpWidget(
      _host(testCase, onRuntime: (value) => runtime = value),
    );
    await tester.pumpAndSettle();
    expect(find.text('ابدأ جولة سريعة'), findsOneWidget);

    await tester.tap(find.byTooltip('إخفاء'));
    await tester.pumpAndSettle();
    expect(find.text('ابدأ جولة سريعة'), findsNothing);
    expect(
      runtime!.preferences.isPromptDismissed(
        testCase.tour.screenId,
        testCase.role,
      ),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(testCase, onRuntime: (value) => runtime = value),
    );
    await tester.pumpAndSettle();

    expect(find.text('ابدأ جولة سريعة'), findsNothing);
  });

  test('role gates match the requested tour visibility', () {
    expect(serviceSettingsTour.rolePredicate!('overall_helper'), isFalse);
    expect(serviceSettingsTour.rolePredicate!('stage_leader'), isFalse);
    expect(serviceSettingsTour.rolePredicate!('class_servant'), isFalse);
    expect(serviceSettingsTour.rolePredicate!('class_leader'), isFalse);
    expect(serviceSettingsTour.rolePredicate!('overall_leader'), isTrue);
    expect(serviceSettingsTour.rolePredicate!('super_admin'), isTrue);

    for (final role in [
      'stage_leader',
      'class_servant',
      'class_leader',
    ]) {
      expect(exportTour.rolePredicate!(role), isFalse);
      expect(graduationTour.rolePredicate!(role), isFalse);
    }

    expect(servantsTour.rolePredicate!('class_leader'), isTrue);
    expect(
      servantsTourForRole('class_leader').steps.first.permissionPredicate!(),
      isFalse,
    );
    expect(
      servantsTourForRole('overall_helper').steps.first.permissionPredicate!(),
      isTrue,
    );
    expect(structureSettingsTour.rolePredicate!('overall_helper'), isTrue);
    expect(structureSettingsTour.rolePredicate!('class_servant'), isFalse);
    expect(structureSettingsTour.rolePredicate!('class_leader'), isFalse);
    expect(systemSettingsTour.rolePredicate, isNull);
    final readOnlyStudentTour =
        StudentsTours.studentDetailsTour(canEdit: false);
    final editableStudentTour =
        StudentsTours.studentDetailsTour(canEdit: true);
    expect(
      readOnlyStudentTour.steps
          .firstWhere((step) => step.targetId == 'student_edit')
          .permissionPredicate!(),
      isFalse,
    );
    expect(
      readOnlyStudentTour.steps
          .firstWhere((step) => step.targetId == 'student_archive')
          .permissionPredicate!(),
      isFalse,
    );
    expect(
      editableStudentTour.steps
          .firstWhere((step) => step.targetId == 'student_edit')
          .permissionPredicate!(),
      isTrue,
    );
    final approvableStudentTour = StudentsTours.studentDetailsTour(
      canEdit: false,
      canApprove: true,
    );
    expect(
      editableStudentTour.steps
          .firstWhere((step) => step.targetId == 'student_approve')
          .permissionPredicate!(),
      isFalse,
    );
    expect(
      approvableStudentTour.steps
          .firstWhere((step) => step.targetId == 'student_approve')
          .permissionPredicate!(),
      isTrue,
    );
  });
}
