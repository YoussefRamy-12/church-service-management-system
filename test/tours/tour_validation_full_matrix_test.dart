@Tags(['tour-full-matrix'])
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/golden_test_helper.dart';
import 'tour_screen_catalog.dart';
import 'tour_validation_harness.dart';
import 'tour_validation_rules.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final violations = <TourViolation>[];

  setUpAll(() async {
    await ensureGoldenTestSetup();
    installMockPlatformChannels();
  });

  for (final entry in tourScreenCatalog) {
    for (final role in entry.eligibleRoles) {
      testWidgets(
        'full matrix tour ${entry.screenId} [$role]',
        (tester) async {
          for (final config in remainingTourValidationConfigs) {
            await validateScreenTourRun(
              tester: tester,
              entry: entry,
              role: role,
              config: config,
              violations: violations,
            );
          }
        },
        timeout: const Timeout(Duration(seconds: 120)),
      );
    }
  }

  test('full matrix passes with zero violations', () {
    final active = violations.where((v) => !isAllowlistedViolation(v)).toList();
    final report = formatViolationReport(violations);
    debugPrint(report);
    expect(active, isEmpty, reason: report);
  });
}
