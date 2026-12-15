import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/follow_up/presentation/tours/follow_up_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FollowUpTours definitions', () {
    test('followUpHubTour has expected screenId and targetIds', () {
      final tour = FollowUpTours.followUpHubTour();
      expect(tour.screenId, FollowUpTours.followUpHubScreenId);
      expect(
        tour.steps.map((s) => s.targetId).toList(),
        [
          'follow_up_hub_tabs',
          'follow_up_hub_search',
          'follow_up_hub_first_card',
        ],
      );
    });

    test('createFollowUpCaseTour gates assign servants step on isLeader', () {
      final leaderTour = FollowUpTours.createFollowUpCaseTour(isLeader: true);
      expect(leaderTour.screenId, FollowUpTours.createFollowUpCaseScreenId);
      expect(
        leaderTour.steps.map((s) => s.targetId).toList(),
        [
          'create_case_student_selector',
          'create_case_priority_reason',
          'create_case_assign_servants',
          'create_case_submit',
        ],
      );
      final leaderAssignStep = leaderTour.steps
          .firstWhere((s) => s.targetId == 'create_case_assign_servants');
      expect(leaderAssignStep.permissionPredicate!(), isTrue);

      final servantTour =
          FollowUpTours.createFollowUpCaseTour(isLeader: false);
      final servantAssignStep = servantTour.steps
          .firstWhere((s) => s.targetId == 'create_case_assign_servants');
      expect(servantAssignStep.permissionPredicate!(), isFalse);
    });

    test('followUpCaseDetailsTour has expected screenId and targetIds', () {
      final tour = FollowUpTours.followUpCaseDetailsTour();
      expect(tour.screenId, FollowUpTours.followUpCaseDetailsScreenId);
      expect(
        tour.steps.map((s) => s.targetId).toList(),
        [
          'case_details_status_changer',
          'case_details_assigned_servants',
          'case_details_activity_timeline',
        ],
      );
    });

    testWidgets('TourTarget widgets preserve child and register keys',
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
                  id: 'create_case_student_selector',
                  child: Text('Selector'),
                ),
                TourTarget(
                  id: 'case_details_status_changer',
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
