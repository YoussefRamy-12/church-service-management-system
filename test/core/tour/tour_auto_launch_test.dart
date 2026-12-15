import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/attendance/presentation/tours/attendance_tours.dart';
import 'package:church_service_management_system/features/follow_up/presentation/tours/follow_up_tours.dart';
import 'package:church_service_management_system/features/reports/presentation/tours/reports_tours.dart';
import 'package:church_service_management_system/features/service/presentation/tours/dashboard_tours.dart';
import 'package:church_service_management_system/features/settings/presentation/tours/account_settings_tour.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import 'package:church_service_management_system/features/students/presentation/tours/students_tours.dart';
import 'package:church_service_management_system/features/weekly_prep/presentation/tours/weekly_prep_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AutoTourCase {
  const _AutoTourCase(this.name, this.tour, this.role);

  final String name;
  final ScreenTour tour;
  final String role;
}

const _roles = <String>[
  'super_admin',
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'class_leader',
  'class_servant',
];

List<_AutoTourCase> _cases() {
  final result = <_AutoTourCase>[];

  for (final role in _roles) {
    final dashboard = dashboardTourForRole(role);
    if (dashboard != null) {
      result.add(_AutoTourCase('dashboard/$role', dashboard, role));
    }

    result.add(
      _AutoTourCase(
        'students/$role',
        StudentsTours.studentsTour(canAdd: true),
        role,
      ),
    );
    result.add(_AutoTourCase('attendance/$role', meetingListTour, role));
    result.add(_AutoTourCase('follow-up/$role', followUpHubTour, role));
    result.add(
      _AutoTourCase('spiritual-notebook/$role', spiritualNotebookTour, role),
    );
    result.add(_AutoTourCase('weekly-prep/$role', weeklyPrepTour, role));

    if (reportsTour.rolePredicate?.call(role) ?? true) {
      result.add(_AutoTourCase('reports/$role', reportsTour, role));
    }
  }

  return result;
}

Widget _host(
  _AutoTourCase testCase, {
  required TourLaunchMode mode,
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
            mode: mode,
            child: Scaffold(
              body: Column(
                children: [
                  for (final step in testCase.tour.steps)
                    TourTarget(
                      id: step.targetId,
                      child: SizedBox(
                        height: 48,
                        child: Text(step.targetId),
                      ),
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

  for (final testCase in _cases()) {
    testWidgets(
      'AUTO ${testCase.name} starts once, marks seen at start and does not restart after skip',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        TourRuntime? runtime;

        await tester.pumpWidget(
          _host(
            testCase,
            mode: TourLaunchMode.automatic,
            onRuntime: (value) => runtime = value,
          ),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 150));

        expect(runtime, isNotNull);
        expect(
          runtime!.runner.isRunning,
          isTrue,
          reason: '${testCase.name} should auto-start for ${testCase.role}',
        );
        expect(
          runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
          isTrue,
          reason: 'Seen must be persisted as soon as the tour starts.',
        );

        await tester.tap(find.text('تخطي الجولة'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(
          runtime!.runner.isRunning,
          isFalse,
          reason: '${testCase.name} must not start a second time after Skip.',
        );
      },
    );
  }

  testWidgets(
    'all AUTO screen-role combinations remain idle when automatic tours are disabled',
    (tester) async {
      for (final testCase in _cases()) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        SharedPreferences.setMockInitialValues({
          TourPreferences.autoToursEnabledKey: false,
        });
        TourRuntime? runtime;

        await tester.pumpWidget(
          _host(
            testCase,
            mode: TourLaunchMode.automatic,
            onRuntime: (value) => runtime = value,
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime, isNotNull);
        expect(
          runtime!.runner.isRunning,
          isFalse,
          reason: '${testCase.name} must respect the disabled auto-tour switch.',
        );
        expect(
          runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
          isFalse,
        );
      }
    },
  );

  testWidgets(
    'AUTO tour does not restart after it is manually replayed and finished',
    (tester) async {
      final testCase = _cases().first;
      SharedPreferences.setMockInitialValues({});
      TourRuntime? runtime;

      await tester.pumpWidget(
        _host(
          testCase,
          mode: TourLaunchMode.automatic,
          onRuntime: (value) => runtime = value,
        ),
      );
      await tester.pumpAndSettle();
      expect(runtime!.runner.isRunning, isTrue);

      await tester.tap(find.text('تخطي الجولة'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1000));

      expect(await runtime!.replayCurrentScreen(), isTrue);
      await tester.pumpAndSettle();
      expect(runtime!.runner.isRunning, isTrue);

      for (var i = 0; i < testCase.tour.steps.length - 1; i++) {
        await tester.tap(find.text('التالي').last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('إنهاء').last);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(runtime!.runner.isRunning, isFalse);
      expect(
        runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
        isTrue,
      );
    },
  );
}
