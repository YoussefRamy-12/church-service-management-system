import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/follow_up/presentation/tours/follow_up_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Follow-up tour definitions', () {
    test('hub tour exposes the expected screen and targets', () {
      expect(followUpHubTour.screenId, 'follow_up_hub');
      expect(
        followUpHubTour.steps.map((step) => step.targetId).toList(),
        [
          FollowUpTourIds.hubTabs,
          FollowUpTourIds.hubFilter,
          FollowUpTourIds.hubFirstCard,
        ],
      );
    });

    test('create-case tour exposes its current targets', () {
      expect(createFollowUpCaseTour.screenId, 'follow_up_create');
      expect(
        createFollowUpCaseTour.steps.map((step) => step.targetId).toList(),
        [
          FollowUpTourIds.createStudent,
          FollowUpTourIds.createPriority,
          FollowUpTourIds.createAssignServants,
          FollowUpTourIds.createSubmit,
        ],
      );
    });

    test('case-details tour exposes its expected targets', () {
      expect(followUpCaseDetailsTour.screenId, 'follow_up_details');
      expect(
        followUpCaseDetailsTour.steps.map((step) => step.targetId).toList(),
        [
          FollowUpTourIds.detailsStatus,
          FollowUpTourIds.detailsServants,
          FollowUpTourIds.detailsTimeline,
        ],
      );
    });

    testWidgets('TourTarget preserves its child and registers keys',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TourTarget(
                  id: 'follow_up_hub_tabs',
                  child: Text('Tabs', key: Key('tabs_key')),
                ),
                TourTarget(
                  id: 'follow_up_create_student',
                  child: Text('Selector'),
                ),
                TourTarget(
                  id: 'follow_up_details_status',
                  child: Text('Status'),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('tabs_key')), findsOneWidget);
      expect(find.text('Tabs'), findsOneWidget);
      expect(find.text('Selector'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
    });
  });
}
