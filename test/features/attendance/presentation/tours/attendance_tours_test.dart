import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/attendance/presentation/tours/attendance_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('attendance_tours', () {
    test(
      'attendanceClassPickerTour restricts to multi-class/stage roles',
      () {
        final predicate = attendanceClassPickerTour.rolePredicate!;
        expect(predicate('overall_leader'), isTrue);
        expect(predicate('overall_helper'), isTrue);
        expect(predicate('stage_leader'), isTrue);
        expect(predicate('super_admin'), isTrue);

        expect(predicate('class_leader'), isFalse);
        expect(predicate('class_servant'), isFalse);
      },
    );

    test('meetingSchedulesTour rolePredicate restricts to leadership roles', () {
      final predicate = meetingSchedulesTour.rolePredicate!;
      expect(predicate('overall_leader'), isTrue);
      expect(predicate('overall_helper'), isTrue);
      expect(predicate('super_admin'), isTrue);

      expect(predicate('stage_leader'), isFalse);
      expect(predicate('class_leader'), isFalse);
      expect(predicate('class_servant'), isFalse);
    });

    test('all attendance ScreenTours have non-empty steps and unique targetIds', () {
      final tours = [
        meetingListTour,
        attendanceClassPickerTour,
        attendanceSessionTour,
        qrScanTour,
        meetingSchedulesTour,
      ];

      final allTargetIds = <String>{};
      for (final tour in tours) {
        expect(tour.steps, isNotEmpty);
        for (final step in tour.steps) {
          expect(step.targetId, isNotEmpty);
          expect(step.titleAr, isNotEmpty);
          expect(step.bodyAr, isNotEmpty);
          expect(allTargetIds.add(step.targetId), isTrue);
        }
      }
    });

    testWidgets('TourTarget registers targetId and preserves child Key', (
      tester,
    ) async {
      const childKey = Key('attendance_meeting_1');
      late TourRegistry registry;
      await tester.pumpWidget(
        MaterialApp(
          home: TourRegistryScope(
            child: Scaffold(
              body: Builder(
                builder: (context) {
                  registry = TourRegistryScope.of(context);
                  return const TourTarget(
                    id: AttendanceTourIds.firstMeetingCard,
                    child: SizedBox(key: childKey, width: 100, height: 40),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(childKey), findsOneWidget);
      expect(registry.getKey(AttendanceTourIds.firstMeetingCard), isNotNull);
    });
  });
}
