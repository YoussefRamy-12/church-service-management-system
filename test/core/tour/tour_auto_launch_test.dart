import 'package:church_service_management_system/app/app_shell.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AutoTourCase {
  const _AutoTourCase(
    this.name,
    this.tour,
    this.role, {
    required this.ready,
    required this.requiredMountedTargets,
  });

  final String name;
  final ScreenTour tour;
  final String role;
  final bool ready;
  final int requiredMountedTargets;
}

const _roles = <String>[
  'super_admin',
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'class_leader',
  'class_servant',
];

const _autoRoutes = <MapEntry<String, String>>[
  MapEntry('dashboard', '/service/tour-test/dashboard'),
  MapEntry('students', '/service/tour-test/students'),
  MapEntry('attendance', '/service/tour-test/attendance'),
  MapEntry('follow-up', '/service/tour-test/follow-up'),
  MapEntry('spiritual-notebook', '/service/tour-test/spiritual-notebook'),
  MapEntry('weekly-prep', '/service/tour-test/prep'),
  MapEntry('reports', '/service/tour-test/reports'),
];

List<_AutoTourCase> _cases() {
  final result = <_AutoTourCase>[];
  const serviceId = 'tour-test';

  for (final role in _roles) {
    for (final route in _autoRoutes) {
      final config = resolveServiceTour(
        route.value,
        serviceId: serviceId,
        role: role,
        canAddStudents: true,
      );
      final tour = config.tour;
      if (tour == null ||
          config.mode != TourLaunchMode.automatic ||
          (tour.rolePredicate != null && !tour.rolePredicate!(role))) {
        continue;
      }
      result.add(
        _AutoTourCase(
          '${route.key}/$role',
          tour,
          role,
          ready: config.ready,
          requiredMountedTargets: config.requiredMountedTargets,
        ),
      );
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
            ready: testCase.ready,
            requiredMountedTargets: testCase.requiredMountedTargets,
            child: Scaffold(
              body: Column(
                children: [
                  for (final step in testCase.tour.steps.where(
                    (step) => step.permissionPredicate?.call() ?? true,
                  ))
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

  test('production route resolver exposes every AUTO screen for eligible roles', () {
    for (final role in _roles) {
      for (final route in _autoRoutes) {
        final config = resolveServiceTour(
          route.value,
          serviceId: 'tour-test',
          role: role,
          canAddStudents: true,
        );
        final tour = config.tour;
        if (tour == null ||
            (tour.rolePredicate != null && !tour.rolePredicate!(role))) {
          continue;
        }
        expect(
          config.mode,
          TourLaunchMode.automatic,
          reason: '${route.key} must remain AUTO for $role.',
        );
        expect(
          config.ready,
          isTrue,
          reason: '${route.key} must wait on mounted targets, not a permanently false ready flag.',
        );
      }
    }
  });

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

  for (final testCase in _cases()) {
    testWidgets(
      'AUTO current-screen menu replays ${testCase.name} with auto tours disabled',
      (tester) async {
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
        expect(runtime!.runner.isRunning, isFalse);

        await tester.tap(find.byTooltip('المساعدة'));
        await tester.pumpAndSettle();
        expect(find.text('جولة هذه الشاشة'), findsOneWidget);
        expect(find.text('مركز المساعدة'), findsOneWidget);

        await tester.tap(find.text('جولة هذه الشاشة'));
        await tester.pumpAndSettle();

        expect(runtime!.runner.isRunning, isTrue);
        expect(
          runtime!.preferences.isSeen(testCase.tour.screenId, testCase.role),
          isTrue,
        );

        await tester.tap(find.text('تخطي الجولة'));
        await tester.pumpAndSettle();
      },
    );
  }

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
