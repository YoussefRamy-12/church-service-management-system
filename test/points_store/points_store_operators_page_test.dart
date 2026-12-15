import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/auth.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/points_store_operator.dart';
import 'package:church_service_management_system/features/points_store/domain/exceptions/points_store_operator_exception.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/points_store_operator_repository.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_operator_error_messages.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_operators_page.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_operators_providers.dart';

class _FakePointsStoreOperatorRepository
    implements PointsStoreOperatorRepository {
  _FakePointsStoreOperatorRepository(
    this.operators, {
    this.accountStatuses = const {},
  });

  List<PointsStoreOperator> operators;
  final Map<String, String> accountStatuses;
  int listCalls = 0;
  int grantCalls = 0;
  int revokeCalls = 0;
  Object? grantError;
  Object? revokeError;

  @override
  Future<List<PointsStoreOperator>> listOperators(String serviceId) async {
    listCalls++;
    return List.unmodifiable(
      operators.where(
        (operator) =>
            (accountStatuses[operator.userId] ?? 'active') == 'active',
      ),
    );
  }

  @override
  Future<void> grant(String serviceId, String userId) async {
    grantCalls++;
    if (grantError != null) throw grantError!;
    operators = operators.map((operator) {
      if (operator.userId != userId) return operator;
      return PointsStoreOperator(
        userId: operator.userId,
        servantName: operator.servantName,
        role: operator.role,
        grantedAt: DateTime.utc(2026, 12, 14),
      );
    }).toList(growable: false);
  }

  @override
  Future<void> revoke(String serviceId, String userId) async {
    revokeCalls++;
    if (revokeError != null) throw revokeError!;
    operators = operators.map((operator) {
      if (operator.userId != userId) return operator;
      return PointsStoreOperator(
        userId: operator.userId,
        servantName: operator.servantName,
        role: operator.role,
      );
    }).toList(growable: false);
  }
}

class _FakeConnectivityService implements ConnectivityService {
  _FakeConnectivityService(this.online);

  final bool online;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

PointsStoreOperator _operator(
  String userId,
  String name,
  String role, {
  bool granted = false,
}) {
  return PointsStoreOperator(
    userId: userId,
    servantName: name,
    role: role,
    grantedAt: granted ? DateTime.utc(2026, 12, 1) : null,
  );
}

Widget _page({
  required _FakePointsStoreOperatorRepository repository,
  bool online = true,
}) {
  return ProviderScope(
    overrides: [
      pointsStoreOperatorRepositoryProvider.overrideWithValue(repository),
      pointsStoreConnectivityServiceProvider.overrideWithValue(
        _FakeConnectivityService(online),
      ),
      pointsStoreOperatorsAccessProvider.overrideWith(
        (ref, serviceId) async => true,
      ),
    ],
    child: const MaterialApp(
      home: PointsStoreOperatorsPage(serviceId: 'service-1'),
    ),
  );
}

void main() {
  group('PointsStoreOperatorsPage', () {
    testWidgets('shows active servants and no switch for automatic roles', (
      tester,
    ) async {
      final repository = _FakePointsStoreOperatorRepository([
        _operator('leader', 'أمين الخدمة', 'overall_leader'),
        _operator('helper', 'مساعد أمين الخدمة', 'overall_helper'),
        _operator('class-servant', 'خادم الفصل', 'class_servant'),
        _operator('stage-leader', 'أمين المرحلة', 'stage_leader'),
        _operator('class-leader', 'أمين الفصل', 'class_leader'),
        _operator('pending', 'خادم معلق', 'class_servant'),
        _operator('inactive', 'خادم غير نشط', 'class_servant'),
      ], accountStatuses: {
        'pending': 'pending',
        'inactive': 'inactive',
      });

      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();

      expect(find.text('صلاحية نقطة البيع'), findsOneWidget);
      expect(find.text('أمين الخدمة'), findsNWidgets(2));
      expect(find.text('خادم معلق'), findsNothing);
      expect(find.text('خادم غير نشط'), findsNothing);
      expect(find.text('أمين المرحلة'), findsNWidgets(2));
      expect(find.text('أمين الفصل'), findsNWidgets(2));
      expect(find.text('يملك الصلاحية تلقائياً'), findsNWidgets(2));
      expect(
        find.byKey(const Key('points_store_switch_leader')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('points_store_switch_helper')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('points_store_switch_class-servant')),
        findsOneWidget,
      );
      expect(repository.listCalls, 1);
    });

    testWidgets('grant confirmation calls repository once and refreshes list', (
      tester,
    ) async {
      final repository = _FakePointsStoreOperatorRepository([
        _operator('cashier', 'خادم الفصل', 'class_servant'),
      ]);

      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('points_store_switch_cashier')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('منح هذا الخادم صلاحية خصم نقاط الطلاب؟'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'منح الصلاحية'));
      await tester.pumpAndSettle();

      expect(repository.grantCalls, 1);
      expect(repository.revokeCalls, 0);
      expect(repository.listCalls, 2);
      final toggle = tester.widget<Switch>(
        find.byKey(const Key('points_store_switch_cashier')),
      );
      expect(toggle.value, isTrue);
    });

    testWidgets('revoke confirmation calls repository once and refreshes list', (
      tester,
    ) async {
      final repository = _FakePointsStoreOperatorRepository([
        _operator('cashier', 'خادم الفصل', 'class_servant', granted: true),
      ]);

      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('points_store_switch_cashier')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('إلغاء صلاحية خصم نقاط الطلاب عن هذا الخادم؟'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'إلغاء الصلاحية'));
      await tester.pumpAndSettle();

      expect(repository.revokeCalls, 1);
      expect(repository.grantCalls, 0);
      expect(repository.listCalls, 2);
      final toggle = tester.widget<Switch>(
        find.byKey(const Key('points_store_switch_cashier')),
      );
      expect(toggle.value, isFalse);
    });

    testWidgets('maps grant errors and restores the server permission state', (
      tester,
    ) async {
      final repository = _FakePointsStoreOperatorRepository([
        _operator('cashier', 'خادم الفصل', 'class_servant'),
      ])..grantError = const PointsStoreOperatorException(
          code: '22023',
          backendMessage: 'target_must_be_active_servant_in_service',
        );

      await tester.pumpWidget(_page(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('points_store_switch_cashier')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'منح الصلاحية'));
      await tester.pumpAndSettle();

      expect(
        find.text('لا يمكن منح الإذن إلا لخادم نشط في هذه الخدمة.'),
        findsOneWidget,
      );
      expect(repository.grantCalls, 1);
      expect(repository.listCalls, 2);
      expect(
        tester.widget<Switch>(
          find.byKey(const Key('points_store_switch_cashier')),
        ).value,
        isFalse,
      );
    });

    testWidgets('offline state shows message and disables permission switches', (
      tester,
    ) async {
      final repository = _FakePointsStoreOperatorRepository([
        _operator('cashier', 'خادم الفصل', 'class_servant'),
      ]);

      await tester.pumpWidget(_page(repository: repository, online: false));
      await tester.pumpAndSettle();

      expect(
        find.text('هذه الشاشة تحتاج اتصالاً بالإنترنت'),
        findsOneWidget,
      );
      expect(
        tester.widget<Switch>(
          find.byKey(const Key('points_store_switch_cashier')),
        ).onChanged,
        isNull,
      );
    });
  });

  group('pointsStoreOperatorsAccessProvider', () {
    Future<bool> accessFor(SessionIdentity? identity) async {
      final container = ProviderContainer(
        overrides: [
          currentSessionIdentityProvider.overrideWith((ref) async => identity),
        ],
      );
      addTearDown(container.dispose);
      return container.read(
        pointsStoreOperatorsAccessProvider('service-1').future,
      );
    }

    ServantProfile servant(String role, {String serviceId = 'service-1'}) =>
        ServantProfile(
          id: 'profile-$role',
          authUserId: 'user-$role',
          serviceId: serviceId,
          name: 'خادم اختبار',
          role: role,
          accountStatus: 'active',
        );

    test('class servant, class leader and stage leader are denied', () async {
      for (final role in [
        'class_servant',
        'class_leader',
        'stage_leader',
      ]) {
        expect(await accessFor(ServantIdentity(servant(role))), isFalse);
      }
    });

    test('overall leader and overall helper are allowed only for their service', (
    ) async {
      expect(
        await accessFor(ServantIdentity(servant('overall_leader'))),
        isTrue,
      );
      expect(
        await accessFor(ServantIdentity(servant('overall_helper'))),
        isTrue,
      );
      expect(
        await accessFor(
          ServantIdentity(servant('overall_leader', serviceId: 'service-2')),
        ),
        isFalse,
      );
    });

    test('inactive overall servant is denied', () async {
      final inactive = servant('overall_leader').copyWith(
        accountStatus: 'inactive',
      );
      expect(await accessFor(ServantIdentity(inactive)), isFalse);
    });

    test('multi-service identity is allowed only through its matching service profile', () async {
      expect(
        await accessFor(
          MultiServiceServantIdentity([
            servant('class_servant', serviceId: 'service-2'),
            servant('overall_helper'),
          ]),
        ),
        isTrue,
      );
      expect(
        await accessFor(
          MultiServiceServantIdentity([
            servant('overall_leader', serviceId: 'service-2'),
          ]),
        ),
        isFalse,
      );
    });

    test('active super admin is allowed; unknown identity fails closed', () async {
      expect(
        await accessFor(
          const SuperAdminIdentity(
            SystemAdminProfile(
              id: 'admin-1',
              authUserId: 'admin-user',
              status: 'active',
            ),
          ),
        ),
        isTrue,
      );
      expect(await accessFor(null), isFalse);
    });

    test('redirect helper allows authorized identity and redirects others', () {
      expect(pointsStoreOperatorsRedirectTarget('service-1', true), isNull);
      expect(
        pointsStoreOperatorsRedirectTarget('service-1', false),
        '/session',
      );
    });
  });

  test('all RPC error codes have Arabic messages', () {
    expect(
      pointsStoreOperatorErrorMessage(
        const PointsStoreOperatorException(
          code: '42501',
          backendMessage: 'points_store_operator_grant_not_authorized',
        ),
      ),
      'ليس لديك صلاحية منح إذن نقطة البيع لهذه الخدمة.',
    );
    expect(
      pointsStoreOperatorErrorMessage(
        const PointsStoreOperatorException(
          code: '22023',
          backendMessage: 'target_must_be_active_servant_in_service',
        ),
      ),
      'لا يمكن منح الإذن إلا لخادم نشط في هذه الخدمة.',
    );
    expect(
      pointsStoreOperatorErrorMessage(
        const PointsStoreOperatorException(
          code: '42501',
          backendMessage: 'points_store_operator_revoke_not_authorized',
        ),
      ),
      'ليس لديك صلاحية إلغاء إذن نقطة البيع لهذه الخدمة.',
    );
    expect(
      pointsStoreOperatorErrorMessage(
        const PointsStoreOperatorException(
          code: 'P0002',
          backendMessage: 'active_points_store_operator_not_found',
        ),
      ),
      'هذا الخادم لا يملك إذن نقطة البيع حاليًا.',
    );
  });
}
