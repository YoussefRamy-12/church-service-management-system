import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/auth.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/points_analytics.dart';
import 'package:church_service_management_system/features/points_store/domain/exceptions/points_analytics_exception.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/points_analytics_repository.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_analytics_error_messages.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_analytics_page.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_analytics_providers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _serviceId = 'service-analytics';

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity(this.online);

  final bool online;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeAnalyticsRepository implements PointsAnalyticsRepository {
  _FakeAnalyticsRepository({
    this.seasons = const [],
    required this.result,
  });

  List<PointsAnalyticsSeason> seasons;
  PointsAnalyticsResult result;
  int seasonsCalls = 0;
  final List<({
    String serviceId,
    PointsAnalyticsMetric metric,
    String? seasonId,
    bool allSeasons,
  })> analyticsCalls = [];

  @override
  Future<List<PointsAnalyticsSeason>> getSeasons({
    required String serviceId,
  }) async {
    seasonsCalls++;
    return seasons;
  }

  @override
  Future<PointsAnalyticsResult> getAnalytics({
    required String serviceId,
    required PointsAnalyticsMetric metric,
    String? seasonId,
    bool allSeasons = false,
  }) async {
    analyticsCalls.add((
      serviceId: serviceId,
      metric: metric,
      seasonId: seasonId,
      allSeasons: allSeasons,
    ));
    return result;
  }
}

PointsAnalyticsResult _result({
  int members = 3,
  num total = 130,
  num mean = 43.3,
  bool noPoints = false,
}) {
  return PointsAnalyticsResult(
    seasonId: 'season-current',
    startedAt: DateTime(2026, 12, 1),
    endedAt: null,
    metric: PointsAnalyticsMetric.earned,
    allSeasons: false,
    summary: PointsAnalyticsSummary(
      membersCount: members,
      total: total,
      mean: mean,
      median: noPoints ? 0 : 40,
      min: 0,
      max: noPoints ? 0 : 90,
      range: noPoints ? 0 : 90,
      q1: noPoints ? 0 : 20,
      q3: noPoints ? 0 : 65,
      stddev: noPoints ? 0 : 36.7,
    ),
    buckets: noPoints
        ? [PointsAnalyticsBucket(from: 0, to: 0, count: members)]
        : const [
      PointsAnalyticsBucket(from: 0, to: 10, count: 1),
      PointsAnalyticsBucket(from: 10, to: 20, count: 0),
      PointsAnalyticsBucket(from: 20, to: 30, count: 0),
      PointsAnalyticsBucket(from: 30, to: 40, count: 1),
      PointsAnalyticsBucket(from: 40, to: 50, count: 0),
      PointsAnalyticsBucket(from: 50, to: 60, count: 0),
      PointsAnalyticsBucket(from: 60, to: 70, count: 0),
      PointsAnalyticsBucket(from: 70, to: 80, count: 0),
      PointsAnalyticsBucket(from: 80, to: 90, count: 0),
      PointsAnalyticsBucket(from: 90, to: 100, count: 1),
    ],
    weeklySeries: noPoints ? const [] : [
      PointsAnalyticsWeek(
        weekStart: DateTime(2026, 11, 23),
        earned: 40,
        spent: 10,
      ),
      PointsAnalyticsWeek(
        weekStart: DateTime(2026, 11, 30),
        earned: 90,
        spent: 15,
      ),
    ],
    topStudents: noPoints ? const [] : const [
      PointsAnalyticsTopStudent(
        displayName: 'مينا فؤاد',
        className: 'فصل مارمرقس',
        value: 90,
      ),
      PointsAnalyticsTopStudent(
        displayName: 'بيشوي عادل',
        className: 'فصل مارجرجس',
        value: 40,
      ),
    ],
  );
}

Widget _page({
  required _FakeAnalyticsRepository repository,
  bool online = true,
  double width = 800,
  double height = 900,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: [
      pointsAnalyticsRepositoryProvider.overrideWithValue(repository),
      pointsAnalyticsConnectivityProvider.overrideWithValue(
        _FakeConnectivity(online),
      ),
      pointsStoreAnalyticsAccessProvider.overrideWith(
        (ref, serviceId) async => true,
      ),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          textScaler: TextScaler.linear(textScale),
        ),
        child: const Scaffold(
          body: PointsAnalyticsPage(serviceId: _serviceId),
        ),
      ),
    ),
  );
}

ServantProfile _servant(String role, {String serviceId = _serviceId}) {
  return ServantProfile(
    id: 'profile-$role',
    authUserId: 'user-$role',
    serviceId: serviceId,
    name: 'خادم اختبار',
    role: role,
    accountStatus: 'active',
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  group('PointsAnalyticsPage', () {
    testWidgets('renders summary cards and both charts', (tester) async {
      final repository = _FakeAnalyticsRepository(result: _result());
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      expect(find.text('تحليلات النقاط'), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_members_count')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_mean')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_median')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_min')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_max')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_range')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_q1')), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_q3')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('analytics_summary_members_count')),
          matching: find.text(NumberFormat.decimalPattern('ar').format(3)),
        ),
        findsOneWidget,
      );
      final expectedValues = <String, String>{
        'members_count': NumberFormat.decimalPattern('ar').format(3),
        'mean': NumberFormat('0.0', 'ar').format(43.3),
        'median': NumberFormat('0.0', 'ar').format(40),
        'min': NumberFormat('0.0', 'ar').format(0),
        'max': NumberFormat('0.0', 'ar').format(90),
        'range': NumberFormat('0.0', 'ar').format(90),
        'q1': NumberFormat('0.0', 'ar').format(20),
        'q3': NumberFormat('0.0', 'ar').format(65),
      };
      for (final entry in expectedValues.entries) {
        expect(
          find.descendant(
            of: find.byKey(Key('analytics_summary_${entry.key}')),
            matching: find.text(entry.value),
          ),
          findsOneWidget,
        );
      }
      // The analytics body is a lazy ListView. Bring each chart and the
      // top-student row into the viewport before asserting that it is built.
      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.byType(BarChart),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BarChart), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byType(LineChart),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LineChart), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('مينا فؤاد'),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('مينا فؤاد'), findsOneWidget);
      expect(repository.seasonsCalls, 1);
      expect(repository.analyticsCalls.single.metric, PointsAnalyticsMetric.earned);
      expect(repository.analyticsCalls.single.seasonId, isNull);
      expect(repository.analyticsCalls.single.allSeasons, isFalse);
    });

    testWidgets('metric switching sends the selected metric to the repository', (
      tester,
    ) async {
      final repository = _FakeAnalyticsRepository(result: _result());
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('points_analytics_metric_spent')));
      await tester.pumpAndSettle();

      expect(repository.analyticsCalls, hasLength(2));
      expect(repository.analyticsCalls.last.metric, PointsAnalyticsMetric.spent);
      expect(repository.analyticsCalls.last.seasonId, isNull);
      expect(repository.analyticsCalls.last.allSeasons, isFalse);
    });

    testWidgets('selecting a previous season passes its ID', (tester) async {
      final repository = _FakeAnalyticsRepository(
        seasons: [
          PointsAnalyticsSeason(
            id: 'season-current',
            startedAt: DateTime(2026, 12, 1),
            endedAt: null,
            isCurrent: true,
          ),
          PointsAnalyticsSeason(
            id: 'season-previous',
            startedAt: DateTime(2026, 11, 1),
            endedAt: DateTime(2026, 11, 30),
            isCurrent: false,
          ),
        ],
        result: _result(),
      );
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('points_analytics_season_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('موسم سابق').last);
      await tester.pumpAndSettle();

      expect(repository.analyticsCalls.last.seasonId, 'season-previous');
      expect(repository.analyticsCalls.last.allSeasons, isFalse);
    });

    testWidgets('all seasons disables balance and explains the restriction', (
      tester,
    ) async {
      final repository = _FakeAnalyticsRepository(result: _result());
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('points_analytics_season_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('كل المواسم').last);
      await tester.pumpAndSettle();

      final balanceChip = tester.widget<ChoiceChip>(
        find.byKey(const Key('points_analytics_metric_balance')),
      );
      expect(balanceChip.onSelected, isNull);
      expect(
        find.textContaining('الرصيد الحالي متاح لموسم واحد فقط'),
        findsOneWidget,
      );
      expect(repository.analyticsCalls.last.allSeasons, isTrue);
      expect(repository.analyticsCalls.last.seasonId, isNull);
      expect(repository.analyticsCalls.last.metric, PointsAnalyticsMetric.earned);
    });

    testWidgets('empty active roster shows a friendly empty state', (
      tester,
    ) async {
      final repository = _FakeAnalyticsRepository(
        result: _result(members: 0, total: 0, mean: 0),
      );
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      expect(find.text('لا يوجد تلاميذ نشطون'), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);
    });

    testWidgets('zero-point roster explains that the selected metric is empty', (
      tester,
    ) async {
      final repository = _FakeAnalyticsRepository(
        result: _result(total: 0, mean: 0, noPoints: true),
      );
      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      expect(find.text('لا توجد نقاط في هذا المؤشر'), findsOneWidget);
      expect(find.byKey(const Key('analytics_summary_members_count')), findsOneWidget);
    });

    testWidgets('offline state never loads or displays cached analytics', (
      tester,
    ) async {
      final repository = _FakeAnalyticsRepository(result: _result());
      await tester.pumpWidget(_page(repository: repository, online: false));
      await tester.pumpAndSettle();

      expect(find.text('هذه الشاشة تحتاج اتصالاً بالإنترنت'), findsOneWidget);
      expect(repository.seasonsCalls, 0);
      expect(repository.analyticsCalls, isEmpty);
    });

    testWidgets('390px width at 1.3 text scale has no overflow', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      final repository = _FakeAnalyticsRepository(result: _result());

      await tester.pumpWidget(
        _page(
          repository: repository,
          width: 390,
          height: 844,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final scrollContainer = find.byKey(const Key('points_analytics_scroll'));
      expect(scrollContainer, findsOneWidget);
      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;

      // Verify the responsive page while lazy chart sections enter the
      // viewport; off-screen ListView children are not built yet.
      await tester.scrollUntilVisible(
        find.byType(BarChart),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BarChart), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byType(LineChart),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LineChart), findsOneWidget);
    });
  });

  group('pointsAnalyticsErrorMessage', () {
    test('maps authorization failures without exposing backend text', () {
      expect(
        pointsAnalyticsErrorMessage(
          const PointsAnalyticsException(
            code: '42501',
            backendMessage: 'points_analytics_access_denied',
          ),
        ),
        'لا تملك صلاحية عرض تحليلات النقاط لهذه الخدمة.',
      );
      expect(
        pointsAnalyticsErrorMessage(
          const PointsAnalyticsException(
            code: 'P0002',
            backendMessage: 'points_analytics_season_not_found',
          ),
        ),
        'الموسم المحدد غير موجود أو لم يعد متاحًا.',
      );
    });
  });

  group('pointsStoreAnalyticsCanAccess', () {
    test('super admin is allowed', () {
      expect(
        pointsStoreAnalyticsCanAccess(
          const SuperAdminIdentity(
            SystemAdminProfile(
              id: 'admin',
              authUserId: 'admin-user',
              status: 'active',
            ),
          ),
          _serviceId,
        ),
        isTrue,
      );
    });

    test('overall leader and overall helper are allowed', () {
      expect(
        pointsStoreAnalyticsCanAccess(
          ServantIdentity(_servant('overall_leader')),
          _serviceId,
        ),
        isTrue,
      );
      expect(
        pointsStoreAnalyticsCanAccess(
          ServantIdentity(_servant('overall_helper')),
          _serviceId,
        ),
        isTrue,
      );
    });

    test('class servant, stage leader and POS operator are denied', () {
      for (final role in ['class_servant', 'stage_leader']) {
        expect(
          pointsStoreAnalyticsCanAccess(
            ServantIdentity(_servant(role)),
            _serviceId,
          ),
          isFalse,
        );
      }
      // POS operator is a class-servant capability, not an overall role.
      expect(
        pointsStoreAnalyticsCanAccess(
          ServantIdentity(_servant('class_servant')),
          _serviceId,
        ),
        isFalse,
      );
    });

    test('wrong-service and inactive overall identities are denied', () {
      expect(
        pointsStoreAnalyticsCanAccess(
          ServantIdentity(_servant('overall_leader', serviceId: 'other')),
          _serviceId,
        ),
        isFalse,
      );
      expect(
        pointsStoreAnalyticsCanAccess(
          ServantIdentity(
            _servant('overall_helper').copyWith(accountStatus: 'inactive'),
          ),
          _serviceId,
        ),
        isFalse,
      );
      expect(pointsStoreAnalyticsCanAccess(null, _serviceId), isFalse);
    });
  });
}
