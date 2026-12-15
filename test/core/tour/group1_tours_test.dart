import 'package:church_service_management_system/app/tours/shell_tour.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/help/tours/help_tour.dart';
import 'package:church_service_management_system/features/service/presentation/tours/dashboard_tours.dart';
import 'package:church_service_management_system/features/settings/presentation/tours/account_settings_tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Group 1 ScreenTour definitions', () {
    test('all tours have non-empty screenId and valid steps', () {
      const tours = [
        shellTour,
        stageDashboardTour,
        classDashboardTour,
        helpTour,
        accountSettingsTour,
      ];

      for (final tour in tours) {
        expect(tour.screenId, isNotEmpty);
        expect(tour.steps, isNotEmpty);
        for (final step in tour.steps) {
          expect(step.targetId, isNotEmpty);
          expect(step.titleAr, isNotEmpty);
          expect(step.bodyAr, isNotEmpty);
        }
      }
    });

    test('dashboardTourForRole returns tour for allowed roles and null for disallowed', () {
      const allowedRoles = [
        'super_admin',
        'overall_leader',
        'overall_helper',
        'stage_leader',
        'class_leader',
        'class_servant',
      ];
      for (final role in allowedRoles) {
        final tour = dashboardTourForRole(role);
        expect(tour, isNotNull, reason: 'Expected tour for $role');
        expect(tour!.rolePredicate?.call(role) ?? true, isTrue);
      }

      const disallowedRoles = ['guest', 'unknown', ''];
      for (final role in disallowedRoles) {
        expect(dashboardTourForRole(role), isNull);
      }
    });

    for (final viewport in [
      (name: '390px text scale 1.3', size: const Size(390, 844), scale: 1.3),
      (name: 'desktop width', size: const Size(1280, 800), scale: 1.0),
    ]) {
      testWidgets(
        'every step target mounts in TourRegistryScope at ${viewport.name}',
        (tester) async {
          tester.view.physicalSize = viewport.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          const allTargetIds = [
            ShellTourIds.navigation,
            ShellTourIds.moreButton,
            ShellTourIds.helpButton,
            DashboardTourIds.stageSummary,
            DashboardTourIds.stageClassList,
            DashboardTourIds.classAttendance,
            DashboardTourIds.classStudents,
            HelpTourIds.searchField,
            HelpTourIds.replayToursButton,
            HelpTourIds.faqList,
            AccountSettingsTourIds.themeFontControls,
            AccountSettingsTourIds.autoToursSwitch,
            AccountSettingsTourIds.profileCard,
          ];

          late TourRegistry registry;

          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: viewport.size,
                textScaler: TextScaler.linear(viewport.scale),
              ),
              child: MaterialApp(
                home: TourRegistryScope(
                  child: Scaffold(
                    body: Builder(
                      builder: (context) {
                        registry = TourRegistryScope.of(context);
                        return SingleChildScrollView(
                          child: Column(
                            children: [
                              for (final id in allTargetIds)
                                TourTarget(
                                  id: id,
                                  child: SizedBox(
                                    key: Key('key_$id'),
                                    height: 40,
                                    child: Text(id),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pumpAndSettle();

          for (final id in allTargetIds) {
            expect(
              registry.isMounted(id),
              isTrue,
              reason: 'Target $id should be mounted at ${viewport.name}',
            );
          }
        },
      );
    }
  });
}
