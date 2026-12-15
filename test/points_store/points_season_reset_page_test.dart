import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/points_analytics.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/season_reset_result.dart';
import 'package:church_service_management_system/features/points_store/domain/exceptions/points_season_reset_exception.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/points_analytics_repository.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/season_reset_repository.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_analytics_providers.dart';
import 'package:church_service_management_system/features/points_store/presentation/season_reset_providers.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_season_reset_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Connectivity implements ConnectivityService {
  const _Connectivity(this.online);
  final bool online;
  @override
  Future<bool> get isOnline async => online;
  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _Analytics implements PointsAnalyticsRepository {
  int seasonsCalls = 0;
  int balanceCalls = 0;

  @override
  Future<List<PointsAnalyticsSeason>> getSeasons({required String serviceId}) async {
    seasonsCalls++;
    return [
      PointsAnalyticsSeason(
        id: 'season-new',
        startedAt: DateTime.utc(2026, 12, 15, 12),
        endedAt: null,
        isCurrent: true,
      ),
    ];
  }

  @override
  Future<PointsAnalyticsResult> getAnalytics({
    required String serviceId,
    required PointsAnalyticsMetric metric,
    String? seasonId,
    bool allSeasons = false,
  }) async {
    balanceCalls++;
    return const PointsAnalyticsResult(
      seasonId: 'season-new',
      startedAt: null,
      endedAt: null,
      metric: PointsAnalyticsMetric.balance,
      allSeasons: false,
      summary: PointsAnalyticsSummary(
        membersCount: 9,
        positiveBalanceMembersCount: 2,
        total: 110,
        mean: 12.2,
        median: 0,
        min: 0,
        max: 80,
        range: 80,
        q1: 0,
        q3: 20,
        stddev: 25,
      ),
      buckets: [],
      weeklySeries: [],
      topStudents: [],
    );
  }
}

class _ResetRepository implements SeasonResetRepository {
  Object? failure;
  int calls = 0;

  @override
  Future<SeasonResetResult> resetSeason({
    required String serviceId,
    required String password,
    required String confirmation,
  }) async {
    calls++;
    if (failure != null) throw failure!;
    return const SeasonResetResult(
      newSeasonId: 'season-new',
      studentsWithBalance: 2,
      pointsCleared: 110,
    );
  }
}

ServantProfile _profile(
  String role, {
  String serviceId = 'service-1',
  String status = 'active',
}) => ServantProfile(
  id: 'profile-$role',
  authUserId: 'user-$role',
  serviceId: serviceId,
  name: 'خادم اختبار',
  role: role,
  accountStatus: status,
);

Widget _harness({
  required _ResetRepository resetRepository,
  required _Analytics analytics,
  bool online = true,
  bool allowed = true,
}) => ProviderScope(
  overrides: [
    seasonResetRepositoryProvider.overrideWithValue(resetRepository),
    pointsAnalyticsRepositoryProvider.overrideWithValue(analytics),
    pointsAnalyticsConnectivityProvider.overrideWithValue(_Connectivity(online)),
    pointsSeasonResetAccessProvider.overrideWith((ref, serviceId) async => allowed),
    pointsSeasonResetServiceNameProvider.overrideWith((ref, serviceId) async => 'خدمة اختبار'),
  ],
  child: const MaterialApp(
    home: PointsSeasonResetPage(serviceId: 'service-1'),
  ),
);

Future<void> _scrollToResetForm(WidgetTester tester) async {
  // The form is in the final lazy ListView section and is below the initial
  // viewport on the standard 800x600 widget-test surface.
  await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
  await tester.pumpAndSettle();
}

Future<void> _fillForm(WidgetTester tester) async {
  await _scrollToResetForm(tester);
  await tester.enterText(find.byType(TextField).at(0), 'خدمة اختبار');
  await tester.enterText(find.byType(TextField).at(1), 'test-password');
  await tester.pump();
}

Future<void> _confirmReset(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('points_season_reset_submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('تأكيد وإعادة التعيين'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('access allows only active super admins and service overall leaders/helpers', () {
    const activeAdmin = SuperAdminIdentity(
      SystemAdminProfile(id: 'admin', authUserId: 'user-admin', status: 'active'),
    );
    expect(pointsSeasonResetCanAccess(activeAdmin, 'service-1'), isTrue);
    expect(pointsSeasonResetCanAccess(ServantIdentity(_profile('overall_leader')), 'service-1'), isTrue);
    expect(pointsSeasonResetCanAccess(ServantIdentity(_profile('overall_helper')), 'service-1'), isTrue);

    for (final role in ['stage_leader', 'class_leader', 'class_servant', 'pos_operator']) {
      expect(pointsSeasonResetCanAccess(ServantIdentity(_profile(role)), 'service-1'), isFalse);
    }
    expect(pointsSeasonResetCanAccess(
      ServantIdentity(_profile('overall_leader', serviceId: 'service-2')),
      'service-1',
    ), isFalse);
    expect(pointsSeasonResetCanAccess(
      ServantIdentity(_profile('overall_helper', status: 'inactive')),
      'service-1',
    ), isFalse);
    expect(pointsSeasonResetCanAccess(
      const SuperAdminIdentity(SystemAdminProfile(
        id: 'admin', authUserId: 'user-admin', status: 'inactive')),
      'service-1',
    ), isFalse);
  });

  testWidgets('submit stays disabled until both required fields are filled', (tester) async {
    await tester.pumpWidget(_harness(resetRepository: _ResetRepository(), analytics: _Analytics()));
    await tester.pumpAndSettle();
    await _scrollToResetForm(tester);
    expect(tester.widget<FilledButton>(
      find.byKey(const Key('points_season_reset_submit')),
    ).onPressed, isNull);

    await tester.enterText(find.byType(TextField).at(0), 'خدمة اختبار');
    await tester.pump();
    expect(tester.widget<FilledButton>(
      find.byKey(const Key('points_season_reset_submit')),
    ).onPressed, isNull);

    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.pump();
    expect(tester.widget<FilledButton>(
      find.byKey(const Key('points_season_reset_submit')),
    ).onPressed, isNotNull);
  });

  testWidgets('name mismatch is shown and both fields are cleared', (tester) async {
    final reset = _ResetRepository()..failure = const PointsSeasonResetNameMismatchException();
    await tester.pumpWidget(_harness(resetRepository: reset, analytics: _Analytics()));
    await tester.pumpAndSettle();
    await _fillForm(tester);
    await _confirmReset(tester);

    expect(find.text('اسم الخدمة غير مطابق. اكتبه كما يظهر تمامًا.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text, isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, isEmpty);
  });

  testWidgets('wrong password uses generic message and clears credentials', (tester) async {
    final reset = _ResetRepository()..failure = const PointsSeasonResetWrongPasswordException();
    await tester.pumpWidget(_harness(resetRepository: reset, analytics: _Analytics()));
    await tester.pumpAndSettle();
    await _fillForm(tester);
    await _confirmReset(tester);

    expect(find.text('تعذر التحقق من كلمة المرور. راجع البيانات وحاول مرة أخرى.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text, isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, isEmpty);
  });

  testWidgets('success shows cleared numbers and refreshes analytics and seasons', (tester) async {
    final reset = _ResetRepository();
    final analytics = _Analytics();
    await tester.pumpWidget(_harness(resetRepository: reset, analytics: analytics));
    await tester.pumpAndSettle();
    await _fillForm(tester);
    await _confirmReset(tester);

    expect(find.text('تم بدء موسم جديد بنجاح'), findsOneWidget);
    expect(find.textContaining('تم تصفير أرصدة 2 طالبًا'), findsOneWidget);
    expect(reset.calls, 1);
    expect(analytics.seasonsCalls, greaterThanOrEqualTo(2));
    expect(analytics.balanceCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('offline blocks reset and shows the required message', (tester) async {
    final reset = _ResetRepository();
    await tester.pumpWidget(_harness(
      resetRepository: reset,
      analytics: _Analytics(),
      online: false,
    ));
    await tester.pumpAndSettle();
    await _scrollToResetForm(tester);

    expect(find.text('هذه الشاشة تحتاج اتصالاً بالإنترنت'), findsAtLeastNWidgets(1));
    expect(tester.widget<FilledButton>(
      find.byKey(const Key('points_season_reset_submit')),
    ).onPressed, isNull);
    expect(reset.calls, 0);
  });

  testWidgets('denied identity cannot see the reset form', (tester) async {
    await tester.pumpWidget(_harness(
      resetRepository: _ResetRepository(),
      analytics: _Analytics(),
      allowed: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('غير مسموح'), findsOneWidget);
    expect(find.byKey(const Key('points_season_reset_submit')), findsNothing);
  });

  testWidgets('layout fits 390px at 1.3 text scale', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          textScaler: TextScaler.linear(1.3),
        ),
        child: _harness(resetRepository: _ResetRepository(), analytics: _Analytics()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
