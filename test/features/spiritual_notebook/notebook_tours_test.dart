import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('notebook_tours', () {
    test(
      'spiritualNotebookSettingsTour rolePredicate restricts to canConfigure roles',
      () {
        final predicate = spiritualNotebookSettingsTour.rolePredicate!;
        expect(predicate('overall_leader'), isTrue);
        expect(predicate('overall_helper'), isTrue);
        expect(predicate('super_admin'), isTrue);

        expect(predicate('stage_leader'), isFalse);
        expect(predicate('class_leader'), isFalse);
        expect(predicate('class_servant'), isFalse);
      },
    );

    test('all notebook ScreenTours have non-empty steps and valid targetIds', () {
      final tours = [
        spiritualNotebookTour,
        spiritualNotebookSettingsTour,
        spiritualNotebookStudentTour,
      ];

      for (final tour in tours) {
        expect(tour.steps, isNotEmpty);
        for (final step in tour.steps) {
          expect(step.targetId, isNotEmpty);
          expect(step.titleAr, isNotEmpty);
          expect(step.bodyAr, isNotEmpty);
        }
      }

      final pageTargetIds = spiritualNotebookTour.steps
          .map((s) => s.targetId)
          .toSet();
      expect(
        pageTargetIds,
        containsAll([
          NotebookTourIds.rosterTab,
          NotebookTourIds.leaderboardTab,
          NotebookTourIds.settingsTab,
          NotebookTourIds.firstStudentRow,
          NotebookTourIds.leaderboardInnerTabs,
        ]),
      );

      final studentTargetIds = spiritualNotebookStudentTour.steps
          .map((s) => s.targetId)
          .toSet();
      expect(
        studentTargetIds,
        containsAll([
          NotebookTourIds.studentPointsSummary,
          NotebookTourIds.studentBonusSection,
          NotebookTourIds.studentSaveAction,
        ]),
      );
    });

    testWidgets('TourTarget registers targetId and preserves child Key', (
      tester,
    ) async {
      const childKey = Key('notebook_first_student_1');
      late TourRegistry registry;
      await tester.pumpWidget(
        MaterialApp(
          home: TourRegistryScope(
            child: Scaffold(
              body: Builder(
                builder: (context) {
                  registry = TourRegistryScope.of(context);
                  return const TourTarget(
                    id: NotebookTourIds.firstStudentRow,
                    child: SizedBox(key: childKey, width: 100, height: 40),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(childKey), findsOneWidget);
      expect(
        registry.getKey(NotebookTourIds.firstStudentRow),
        isNotNull,
      );
    });
  });
}
