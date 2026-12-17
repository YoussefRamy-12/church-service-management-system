import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/features/auth/presentation/system_admin_home_page.dart';
import 'package:church_service_management_system/features/bonus_points/bonus_points_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';

void main() {
  const registry = ServiceFeatureRegistry([
    spiritualNotebookFeature,
    pointsStoreFeature,
    bonusPointsFeature,
  ]);

  test('bonus_points route and More-menu segment map to the independent module', () {
    expect(registry.featureForRoute('bonus-points'), 'bonus_points');
    expect(registry.featureForNavSegment('bonus-points'), 'bonus_points');
    expect(
      serviceFeatureRedirectForPath(
        '/service/service-1/bonus-points',
        registry,
        ServiceFeatureSnapshot.offlineDefaults(registry),
      ),
      '/service/service-1/dashboard?moduleDisabled=bonus_points',
    );
  });

  test('bonus_points remains enabled when points_store and notebook are off', () {
    final flags = ServiceFeatureSnapshot.withFallbacks(
      values: {
        'bonus_points': true,
        'points_store': false,
        'spiritual_notebook': false,
      },
      registry: registry,
    );

    expect(flags.isEnabled('bonus_points', registry), isTrue);
    expect(flags.isEnabled('points_store', registry), isFalse);
    expect(registry.dependencyErrors(flags.values), isEmpty);
    expect(
      shouldShowBonusPointsNavItem(
        featureFlags: flags,
        featureRegistry: registry,
        hasRoleAccess: true,
      ),
      isTrue,
    );
    expect(
      shouldShowBonusPointsNavItem(
        featureFlags: flags,
        featureRegistry: registry,
        hasRoleAccess: false,
      ),
      isFalse,
    );
  });

  test('missing registered bonus_points key fails closed', () {
    final flags = ServiceFeatureSnapshot.withFallbacks(
      values: {
        'points_store': true,
        'spiritual_notebook': false,
      },
      registry: registry,
    );

    expect(flags.isEnabled('bonus_points', registry), isFalse);
    expect(flags.isEnabled('points_store', registry), isFalse);
    expect(
      shouldShowBonusPointsNavItem(
        featureFlags: flags,
        featureRegistry: registry,
        hasRoleAccess: true,
      ),
      isFalse,
    );
  });

  testWidgets('service toggle dialog exposes bonus as an independent switch', (
    tester,
  ) async {
    final initial = <String, bool>{
      'spiritual_notebook': false,
      'points_store': false,
      'bonus_points': true,
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceFeatureRegistryProvider.overrideWithValue(registry),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ServiceConfigurationDialog(
                    initialFeatures: initial,
                    onSave: (_, __, ___) async {},
                  ),
                ),
                child: const Text('فتح الإعدادات'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح الإعدادات'));
    await tester.pumpAndSettle();

    final bonusSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('service_feature_bonus_points')),
    );
    expect(bonusSwitch.value, isTrue);
    expect(find.textContaining('يتطلب تفعيل'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(
        find.byKey(const Key('service_feature_points_store')),
      ).value,
      isFalse,
    );
    expect(
      tester.widget<SwitchListTile>(
        find.byKey(const Key('service_feature_spiritual_notebook')),
      ).value,
      isFalse,
    );
  });
}
