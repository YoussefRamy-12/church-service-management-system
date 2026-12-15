import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/points_card.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/points_cards_repository.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_analytics_providers.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_cards_export_dialog.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_cards_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConnectivity implements ConnectivityService {
  const _FakeConnectivity(this.online);
  final bool online;
  @override
  Future<bool> get isOnline async => online;
  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeCardsRepository implements PointsCardsRepository {
  _FakeCardsRepository(this.rows);
  final List<PointsCardStudent> rows;
  String? lastServiceId;
  String? lastClassId;
  List<String>? lastStudentIds;

  @override
  Future<List<PointsCardStudent>> getCardsData({
    required String serviceId,
    String? classId,
    List<String>? studentIds,
  }) async {
    lastServiceId = serviceId;
    lastClassId = classId;
    lastStudentIds = studentIds;
    return rows;
  }
}

Widget _harness({
  required _FakeCardsRepository repository,
  bool online = true,
  String? classId,
}) {
  return ProviderScope(
    overrides: [
      pointsCardsRepositoryProvider.overrideWithValue(repository),
      pointsCardsConnectivityProvider.overrideWithValue(
        _FakeConnectivity(online),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: const Key('open_points_cards_dialog'),
              onPressed: () => showPointsCardsExportDialog(
                context,
                serviceId: 'service-1',
                serviceName: 'خدمة اختبار',
                classId: classId,
                className: classId == null ? null : 'فصل اختبار',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

ServantProfile _profile(String role) => ServantProfile(
  id: 'profile-$role',
  authUserId: 'user-$role',
  serviceId: 'service-1',
  name: 'خادم اختبار',
  role: role,
  accountStatus: 'active',
);

void main() {
  testWidgets('dialog offers both metrics and explains the difference', (tester) async {
    final repository = _FakeCardsRepository(const []);
    await tester.pumpWidget(_harness(repository: repository));
    await tester.tap(find.byKey(const Key('open_points_cards_dialog')));
    await tester.pumpAndSettle();

    expect(find.text('الرصيد الحالي'), findsOneWidget);
    expect(find.text('إجمالي المكتسب في الموسم'), findsOneWidget);
    expect(
      find.textContaining('الرصيد الحالي يشمل المكتسب والمرتجعات'),
      findsOneWidget,
    );
    expect(
      tester.widget<RadioListTile<PointsCardsMetric>>(
        find.byKey(const Key('points_cards_metric_balance')),
      ).groupValue,
      PointsCardsMetric.currentBalance,
    );
    await tester.tap(find.byKey(const Key('points_cards_metric_earned')));
    await tester.pump();
    expect(
      tester.widget<RadioListTile<PointsCardsMetric>>(
        find.byKey(const Key('points_cards_metric_earned')),
      ).groupValue,
      PointsCardsMetric.seasonEarned,
    );
  });

  testWidgets('offline export shows the required Arabic message', (tester) async {
    final repository = _FakeCardsRepository(const []);
    await tester.pumpWidget(_harness(repository: repository, online: false));
    await tester.tap(find.byKey(const Key('open_points_cards_dialog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('points_cards_export_confirm')));
    await tester.pumpAndSettle();

    expect(
      find.text('تصدير بطاقات النقاط يحتاج اتصالاً بالإنترنت'),
      findsOneWidget,
    );
    expect(repository.lastServiceId, isNull);
  });

  testWidgets('empty class scope shows a friendly empty message', (tester) async {
    final repository = _FakeCardsRepository(const []);
    await tester.pumpWidget(
      _harness(repository: repository, classId: 'class-1'),
    );
    await tester.tap(find.byKey(const Key('open_points_cards_dialog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('points_cards_export_confirm')));
    await tester.pumpAndSettle();

    expect(
      find.text('لا يوجد طلاب نشطون في هذا النطاق لإنشاء بطاقات لهم.'),
      findsOneWidget,
    );
    expect(repository.lastClassId, 'class-1');
  });

  test('leadership export access is limited to super admin and overall roles', () {
    final leader = ServantIdentity(_profile('overall_leader'));
    final helper = ServantIdentity(_profile('overall_helper'));
    final classServant = ServantIdentity(_profile('class_servant'));
    final stageLeader = ServantIdentity(_profile('stage_leader'));
    final cashier = ServantIdentity(_profile('pos_operator'));
    const superAdmin = SuperAdminIdentity(
      SystemAdminProfile(
        id: 'admin-1',
        authUserId: 'user-admin',
        status: 'active',
      ),
    );

    expect(pointsStoreAnalyticsCanAccess(leader, 'service-1'), isTrue);
    expect(pointsStoreAnalyticsCanAccess(helper, 'service-1'), isTrue);
    expect(pointsStoreAnalyticsCanAccess(superAdmin, 'service-1'), isTrue);
    expect(pointsStoreAnalyticsCanAccess(classServant, 'service-1'), isFalse);
    expect(pointsStoreAnalyticsCanAccess(stageLeader, 'service-1'), isFalse);
    expect(pointsStoreAnalyticsCanAccess(cashier, 'service-1'), isFalse);
    expect(pointsStoreAnalyticsCanAccess(leader, 'other-service'), isFalse);
  });
}
