import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:church_service_management_system/app/app_shell.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/export/export_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';
import 'package:church_service_management_system/features/weekly_prep/weekly_prep_module.dart';
import 'package:church_service_management_system/core/sync/sync_engine.dart';
import 'package:church_service_management_system/core/sync/sync_engine_provider.dart';
import 'package:church_service_management_system/core/sync/sync_operation.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';

class _NoopTransport implements SyncTransport {
  @override
  Future<void> apply(
    SyncOperation operation,
    Map<String, dynamic> payload,
  ) async {}
}

const _featureRegistry = ServiceFeatureRegistry([
  attendanceFeature,
  followUpFeature,
  reportsFeature,
  weeklyPrepFeature,
  spiritualNotebookFeature,
  exportFeature,
  graduationFeature,
  pointsStoreFeature,
  pointsPosFeature,
  seasonResetFeature,
]);
const _allFeaturesEnabled = <String, bool>{
  'attendance': true,
  'follow_up': true,
  'reports': true,
  'weekly_prep': true,
  'spiritual_notebook': true,
  'export': true,
  'graduation': true,
  'points_store': true,
  'pos': true,
  'season_reset': true,
};

void main() {
  late AppDatabase db;
  late SyncEngine engine;

  setUp(() {
    db = AppDatabase.forTesting();
    engine = SyncEngine(
      queue: SyncQueueRepository(db),
      transport: _NoopTransport(),
      connectivityChecker: () async => [ConnectivityResult.wifi],
    );
  });

  tearDown(() async {
    engine.dispose();
    await db.close();
  });

  const profile = ServantProfile(
    id: 'servant-1',
    authUserId: 'auth-1',
    serviceId: 'service-1',
    name: 'Peter',
    role: 'overall_leader',
    accountStatus: 'active',
  );

  GoRouter buildRouter() => GoRouter(
    initialLocation: '/service/service-1/dashboard',
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(serviceId: 'service-1', child: child),
        routes: [
          for (final segment in [
            'dashboard',
            'students',
            'attendance',
            'follow-up',
            'reports',
            'servants',
            'export',
            'settings',
          ])
            GoRoute(
              path: '/service/service-1/$segment',
              builder: (_, _) =>
                  Scaffold(body: Center(child: Text('SCREEN:$segment'))),
            ),
        ],
      ),
    ],
  );

  Widget buildSubject(GoRouter router) => ProviderScope(
    overrides: [
      serviceFeatureRegistryProvider.overrideWithValue(_featureRegistry),
      serviceFeaturesProvider.overrideWith(
        (ref, serviceId) => Stream.value(
          ServiceFeatureSnapshot(values: _allFeaturesEnabled),
        ),
      ),
      currentServantProfileProvider.overrideWith((ref) async => profile),
      syncEngineProvider.overrideWithValue(engine),
      syncQueueRepositoryProvider.overrideWithValue(SyncQueueRepository(db)),
    ],
    child: MaterialApp.router(locale: const Locale('ar'), routerConfig: router),
  );

  testWidgets('desktop shell navigates through every management workflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 800);
    final router = buildRouter();

    try {
      await tester.pumpWidget(buildSubject(router));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nav_dashboard')), findsOneWidget);

      const workflows = <String, String>{
        'nav_students': 'SCREEN:students',
        'nav_attendance': 'SCREEN:attendance',
        'nav_follow-up': 'SCREEN:follow-up',
        'nav_reports': 'SCREEN:reports',
        'nav_servants': 'SCREEN:servants',
        'nav_export': 'SCREEN:export',
        'nav_settings': 'SCREEN:settings',
        'nav_dashboard': 'SCREEN:dashboard',
      };

      for (final entry in workflows.entries) {
        var finder = find.byKey(Key(entry.key));
        if (finder.evaluate().isEmpty) {
          await tester.drag(find.byType(ListView), const Offset(0, -120));
          await tester.pumpAndSettle();
          finder = find.byKey(Key(entry.key));
        }
        if (finder.evaluate().isEmpty) {
          await tester.drag(find.byType(ListView), const Offset(0, 300));
          await tester.pumpAndSettle();
          finder = find.byKey(Key(entry.key));
        }
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
      }

      await tester.tap(find.byKey(const Key('nav_logout')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/login');
      expect(find.text('LOGIN'), findsOneWidget);
    } finally {
      router.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    }
  });

  testWidgets('mobile shell opens navigation and reaches attendance workflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    final router = buildRouter();

    try {
      await tester.pumpWidget(buildSubject(router));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsOneWidget);
      expect(find.byKey(const Key('nav_status')), findsNothing);

      await tester.tap(find.byKey(const Key('nav_tab_attendance')));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/service/service-1/attendance');
      expect(find.text('SCREEN:attendance'), findsOneWidget);
    } finally {
      router.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    }
  });
}
