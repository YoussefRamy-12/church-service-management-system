import 'package:church_service_management_system/app/app_shell.dart';
import 'package:church_service_management_system/app/design/app_theme.dart';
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
import 'package:church_service_management_system/core/sync/sync_engine_provider.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/auth/domain/repositories/auth_repository.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/follow_up/presentation/follow_up_case_providers.dart';
import 'package:church_service_management_system/features/points_store/points_store.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
  late AppDatabase database;
  late _FakeAuthRepository authRepository;

  setUp(() {
    database = AppDatabase.forTesting();
    authRepository = _FakeAuthRepository();
  });

  tearDown(() async {
    await database.close();
  });

  Future<GoRouter> pumpShell(
    WidgetTester tester, {
    required double width,
    required String location,
    String role = 'class_servant',
    bool systemAdmin = false,
    bool activePosOperator = false,
    double textScale = 1,
    double keyboardInset = 0,
    Map<String, bool>? featureValues,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.resetPhysicalSize);

    final profile = ServantProfile(
      id: 'servant-1',
      authUserId: 'user-1',
      serviceId: 'service-1',
      name: 'خادم الاختبار',
      role: role,
      accountStatus: 'active',
    );
    final SessionIdentity identity = systemAdmin
        ? const SuperAdminIdentity(
            SystemAdminProfile(
              id: 'admin-1',
              authUserId: 'user-1',
              status: 'active',
            ),
          )
        : ServantIdentity(profile);

    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/sync',
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('sync route')),
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('login route')),
          ),
        ),
        GoRoute(
          path: '/service/:serviceId',
          redirect: (context, state) => null,
          routes: [
            ShellRoute(
              builder: (context, state, child) => AppShell(
                serviceId: state.pathParameters['serviceId']!,
                child: Scaffold(body: child),
              ),
              routes: [
                GoRoute(
                  path: 'dashboard',
                  builder: (context, state) => const Text('dashboard page'),
                ),
                GoRoute(
                  path: 'attendance',
                  builder: (context, state) => const Text('attendance page'),
                  routes: [
                    GoRoute(
                      path: 'session/:meetingId/:classId',
                      builder: (context, state) =>
                          const Text('attendance session'),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'students',
                  builder: (context, state) => const Text('students page'),
                ),
                GoRoute(
                  path: 'follow-up',
                  builder: (context, state) => const Text('follow-up page'),
                ),
                GoRoute(
                  path: 'settings',
                  builder: (context, state) => const Text('settings page'),
                  routes: [
                    GoRoute(
                      path: 'structure',
                      builder: (context, state) =>
                          const Text('structure settings'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceFeatureRegistryProvider.overrideWithValue(_featureRegistry),
          serviceFeaturesProvider.overrideWith(
            (ref, serviceId) => Stream.value(
              ServiceFeatureSnapshot(values: featureValues ?? _allFeaturesEnabled),
            ),
          ),
          currentServantProfileProvider.overrideWith((ref) async =>
              systemAdmin ? null : profile),
          currentSessionIdentityProvider.overrideWith((ref) async => identity),
          serviceBrandingAccessProvider.overrideWith(
            (ref, serviceId) async =>
                systemAdmin ||
                role == 'overall_leader' ||
                role == 'overall_helper',
          ),
          pointsStoreOperatorsAccessProvider.overrideWith(
            (ref, serviceId) async =>
                systemAdmin ||
                role == 'overall_leader' ||
                role == 'overall_helper',
          ),
          pointsStorePosAccessProvider.overrideWith(
            (ref, serviceId) async =>
                systemAdmin ||
                role == 'overall_leader' ||
                role == 'overall_helper' ||
                activePosOperator,
          ),
          pointsStoreAnalyticsAccessProvider.overrideWith(
            (ref, serviceId) async =>
                pointsStoreAnalyticsCanAccess(identity, serviceId),
          ),
          pointsSeasonResetAccessProvider.overrideWith(
            (ref, serviceId) async =>
                systemAdmin ||
                role == 'overall_leader' ||
                role == 'overall_helper',
          ),
          followUpStudentItemsProvider.overrideWith(
            (ref, serviceId) async => const [],
          ),
          syncQueueRepositoryProvider.overrideWithValue(
            SyncQueueRepository(database, enabled: false),
          ),
          authRepositoryProvider.overrideWithValue(authRepository),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              viewInsets: EdgeInsets.only(bottom: keyboardInset),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav_tab_more')));
    await tester.pumpAndSettle();
  }

  void testShell(
    String description,
    Future<void> Function(WidgetTester tester) callback,
  ) {
    testWidgets(description, (tester) async {
      try {
        await callback(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  group('responsive navigation layouts', () {
    testShell('390px uses bottom navigation', (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
      );

      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsOneWidget);
      expect(find.byKey(const Key('app_shell_navigation_rail')), findsNothing);
      expect(find.byKey(const Key('app_shell_desktop_sidebar')), findsNothing);
    });

    testShell('keyboard and 1.3 text scale hide the mobile bar without overflow',
        (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        textScale: 1.3,
        keyboardInset: 280,
      );

      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testShell('800px uses a right-side NavigationRail', (tester) async {
      await pumpShell(
        tester,
        width: 800,
        location: '/service/service-1/dashboard',
      );

      expect(find.byKey(const Key('app_shell_navigation_rail')), findsOneWidget);
      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsNothing);
      expect(find.byKey(const Key('app_shell_desktop_sidebar')), findsNothing);
      expect(
        tester.getRect(find.byKey(const Key('app_shell_navigation_rail'))).right,
        closeTo(800, 0.1),
      );
    });

    testShell('1280px keeps the 288px desktop sidebar', (tester) async {
      await pumpShell(
        tester,
        width: 1280,
        location: '/service/service-1/dashboard',
      );

      expect(find.byKey(const Key('app_shell_desktop_sidebar')), findsOneWidget);
      expect(find.byKey(const Key('app_shell_navigation_rail')), findsNothing);
      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsNothing);
      final sidebar = tester.widget<Container>(
        find.byKey(const Key('app_shell_desktop_sidebar')),
      );
      expect(sidebar.constraints?.maxWidth, 288);
    });
  });

  group('service module navigation filtering', () {
    testShell('disabled module entries are hidden for every role', (tester) async {
      await pumpShell(
        tester,
        width: 1280,
        location: '/service/service-1/dashboard',
        role: 'overall_leader',
        featureValues: {
          ..._allFeaturesEnabled,
          'follow_up': false,
          'reports': false,
          'spiritual_notebook': false,
        },
      );

      expect(find.byKey(const Key('nav_follow-up')), findsNothing);
      expect(find.byKey(const Key('nav_reports')), findsNothing);
      expect(find.byKey(const Key('nav_spiritual-notebook')), findsNothing);
      expect(find.byKey(const Key('nav_students')), findsOneWidget);
    });
  });

  group('nested route selection', () {
    testShell('attendance session keeps Attendance selected', (tester) async {
      await pumpShell(
        tester,
        width: 800,
        location: '/service/service-1/attendance/session/meeting-1/class-1',
      );

      final rail = tester.widget<NavigationRail>(
        find.byKey(const Key('app_shell_navigation_rail')),
      );
      expect(rail.selectedIndex, 1);
    });

    testShell('attendance session hides the mobile bottom bar', (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/attendance/session/meeting-1/class-1',
      );

      expect(find.byKey(const Key('app_shell_bottom_navigation')), findsNothing);
    });

    testShell('settings structure selects More', (tester) async {
      await pumpShell(
        tester,
        width: 800,
        location: '/service/service-1/settings/structure',
      );

      final rail = tester.widget<NavigationRail>(
        find.byKey(const Key('app_shell_navigation_rail')),
      );
      expect(rail.selectedIndex, 4);
    });
  });

  group('role-based More visibility', () {
    testShell('system admin sees management, settings and service switch',
        (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        systemAdmin: true,
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_reports')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_servants')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_export')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_graduation')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings/branding')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nav_switch_service')), findsOneWidget);
    });

    testShell('overall leader sees management and service settings',
        (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'overall_leader',
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_reports')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_servants')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_export')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_graduation')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings/branding')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsOneWidget);
      expect(find.byKey(const Key('nav_switch_service')), findsNothing);
    });

    testShell('overall helper sees the service branding entry point', (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'overall_helper',
      );
      await openMore(tester);

      expect(
        find.byKey(const Key('nav_more_settings/branding')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsOneWidget);
    });

    testShell('class leader sees reports but not management settings',
        (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'class_leader',
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_reports')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_servants')), findsNothing);
      expect(find.byKey(const Key('nav_more_export')), findsNothing);
      expect(find.byKey(const Key('nav_more_graduation')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/branding')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsNothing);
    });

    testShell('class servant sees only universally available More items',
        (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'class_servant',
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_prep')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_spiritual-notebook')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_reports')), findsNothing);
      expect(find.byKey(const Key('nav_more_servants')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/branding')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsNothing);
      expect(find.byKey(const Key('nav_more_my-settings')), findsOneWidget);
    });
    testShell('stage leader cannot see points analytics', (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'stage_leader',
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsNothing);
    });

    testShell('active POS operator sees POS only, not analytics or reset', (tester) async {
      await pumpShell(
        tester,
        width: 390,
        location: '/service/service-1/dashboard',
        role: 'class_servant',
        activePosOperator: true,
      );
      await openMore(tester);

      expect(find.byKey(const Key('nav_more_points-store/pos')), findsOneWidget);
      expect(find.byKey(const Key('nav_more_points-store/analytics')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/cards')), findsNothing);
      expect(find.byKey(const Key('nav_more_points-store/season-reset')), findsNothing);
      expect(find.byKey(const Key('nav_more_settings/points-store/operators')), findsNothing);
    });
  });

  testShell('top-bar SyncBadge opens the sync center', (tester) async {
    final router = await pumpShell(
      tester,
      width: 390,
      location: '/service/service-1/dashboard',
    );

    await tester.tap(find.text('تمت المزامنة'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/sync');
  });

  testShell('More sheet is grouped and Logout signs out', (tester) async {
    final router = await pumpShell(
      tester,
      width: 390,
      location: '/service/service-1/dashboard',
      systemAdmin: true,
    );
    await openMore(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();

    expect(find.text('الخدمة'), findsOneWidget);
    expect(find.text('الإدارة'), findsOneWidget);
    expect(find.text('الحساب'), findsOneWidget);
    expect(find.byKey(const Key('nav_logout')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_logout')));
    await tester.pumpAndSettle();

    expect(authRepository.didSignOut, isTrue);
    expect(router.routeInformationProvider.value.uri.path, '/login');
  });
}

class _FakeAuthRepository implements AuthRepository {
  bool didSignOut = false;

  @override
  Future<void> signOut() async {
    didSignOut = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
