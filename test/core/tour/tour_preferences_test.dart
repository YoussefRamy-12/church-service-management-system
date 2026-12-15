import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:church_service_management_system/core/tour/tour_preferences.dart';
import 'package:church_service_management_system/core/tour/tour_runtime_scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('migrates onboarding preferences and seen flags to screen-tour keys', () async {
    SharedPreferences.setMockInitialValues({
      'onboarding_auto_tours_enabled': false,
      'onboarding_seen_students_class_leader_v1': true,
      'onboarding_replay_next_tour': true,
    });
    final sharedPreferences = await SharedPreferences.getInstance();
    final preferences = TourPreferences(sharedPreferences);

    await preferences.migrateLegacyKeys();

    expect(preferences.autoToursEnabled, isFalse);
    expect(preferences.isSeen('students', 'class_leader'), isTrue);
    expect(await preferences.consumeReplayNextTour(), isTrue);
    expect(sharedPreferences.containsKey('onboarding_auto_tours_enabled'), isFalse);
    expect(
      sharedPreferences.containsKey('onboarding_seen_students_class_leader_v1'),
      isFalse,
    );
    expect(sharedPreferences.containsKey('onboarding_replay_next_tour'), isFalse);
  });

  test('current screen-tour keys take precedence over legacy values', () async {
    SharedPreferences.setMockInitialValues({
      TourPreferences.autoToursEnabledKey: true,
      TourPreferences.seenKey('students', 'class_leader'): false,
      'onboarding_auto_tours_enabled': false,
      'onboarding_seen_students_class_leader_v1': true,
    });
    final sharedPreferences = await SharedPreferences.getInstance();
    final preferences = TourPreferences(sharedPreferences);

    await preferences.migrateLegacyKeys();

    expect(preferences.autoToursEnabled, isTrue);
    expect(preferences.isSeen('students', 'class_leader'), isFalse);
    expect(sharedPreferences.containsKey('onboarding_auto_tours_enabled'), isFalse);
    expect(
      sharedPreferences.containsKey('onboarding_seen_students_class_leader_v1'),
      isFalse,
    );
  });

  testWidgets(
    'runtime scope migrates legacy keys before exposing its runtime',
    (tester) async {
    SharedPreferences.setMockInitialValues({
      'onboarding_auto_tours_enabled': false,
    });
    TourRuntime? runtime;

    await tester.pumpWidget(
      TourRuntimeScope(
        child: Builder(
          builder: (context) {
            runtime = TourRuntimeScope.maybeOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(runtime, isNotNull);
      expect(runtime!.preferences.autoToursEnabled, isFalse);
    },
  );
}
