import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/students/presentation/tours/students_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StudentsTours definitions', () {
    test('studentsTour gates add and import steps on canAdd', () {
      final adminTour = StudentsTours.studentsTour(canAdd: true);
      expect(adminTour.screenId, StudentsTours.studentsScreenId);
      expect(
        adminTour.steps.map((s) => s.targetId).toList(),
        [
          'students_search',
          'students_status_filter',
          'students_first_row',
          'students_add',
          'students_import_excel',
        ],
      );
      for (final step in adminTour.steps) {
        if (step.permissionPredicate != null) {
          expect(step.permissionPredicate!(), isTrue);
        }
      }

      final viewerTour = StudentsTours.studentsTour(canAdd: false);
      final addStep = viewerTour.steps.firstWhere((s) => s.targetId == 'students_add');
      final importStep =
          viewerTour.steps.firstWhere((s) => s.targetId == 'students_import_excel');
      expect(addStep.permissionPredicate!(), isFalse);
      expect(importStep.permissionPredicate!(), isFalse);
    });

    test('studentDetailsTour gates edit and archive steps on canEdit', () {
      final editorTour = StudentsTours.studentDetailsTour(canEdit: true);
      expect(editorTour.screenId, StudentsTours.studentDetailsScreenId);
      final editStep = editorTour.steps.firstWhere((s) => s.targetId == 'student_edit');
      final archiveStep =
          editorTour.steps.firstWhere((s) => s.targetId == 'student_archive');
      expect(editStep.permissionPredicate!(), isTrue);
      expect(archiveStep.permissionPredicate!(), isTrue);

      final readOnlyTour = StudentsTours.studentDetailsTour(canEdit: false);
      expect(
        readOnlyTour.steps
            .firstWhere((s) => s.targetId == 'student_edit')
            .permissionPredicate!(),
        isFalse,
      );
      expect(
        readOnlyTour.steps
            .firstWhere((s) => s.targetId == 'student_archive')
            .permissionPredicate!(),
        isFalse,
      );

      final readOnlyApprovalTour = StudentsTours.studentDetailsTour(
        canEdit: false,
        canApprove: false,
      );
      final approvableTour = StudentsTours.studentDetailsTour(
        canEdit: false,
        canApprove: true,
      );
      expect(
        readOnlyApprovalTour.steps
            .firstWhere((s) => s.targetId == 'student_approve')
            .permissionPredicate!(),
        isFalse,
      );
      expect(
        approvableTour.steps
            .firstWhere((s) => s.targetId == 'student_approve')
            .permissionPredicate!(),
        isTrue,
      );
    });

    test('classStudentsTour, addStudentTour, and importStudentsExcelTour have expected targets', () {
      expect(
        StudentsTours.classStudentsTour().steps.map((s) => s.targetId),
        [
          'class_students_header',
          'class_students_search',
          'class_students_first_row',
          'class_students_qr_export',
        ],
      );
      expect(
        StudentsTours.addStudentTour().steps.map((s) => s.targetId),
        [
          'add_student_name',
          'add_student_class_picker',
          'add_student_submit',
        ],
      );
      expect(
        StudentsTours.importStudentsExcelTour().steps.map((s) => s.targetId),
        [
          'import_excel_class_picker',
          'import_excel_download_template',
          'import_excel_file_picker',
          'import_excel_confirm',
        ],
      );
    });
  });

  group('TourTarget registration', () {
    testWidgets('registers and unregisters target ids in TourRegistry', (tester) async {
      late TourRegistry registry;
      await tester.pumpWidget(
        MaterialApp(
          home: TourRegistryScope(
            child: Builder(
              builder: (context) {
                registry = TourRegistryScope.of(context);
                return const Column(
                  children: [
                    TourTarget(id: 'students_search', child: SizedBox(width: 10, height: 10)),
                    TourTarget(id: 'students_add', child: SizedBox(width: 10, height: 10)),
                  ],
                );
              },
            ),
          ),
        ),
      );

      expect(registry.getKey('students_search'), isNotNull);
      expect(registry.getKey('students_add'), isNotNull);
      expect(registry.getKey('missing_target'), isNull);
    });
  });
}
