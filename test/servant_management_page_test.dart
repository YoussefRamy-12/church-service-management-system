import 'package:church_service_management_system/app/design/app_theme.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/servants/domain/repositories/servant_repository.dart';
import 'package:church_service_management_system/features/servants/presentation/servant_management_page.dart';
import 'package:church_service_management_system/features/servants/presentation/servant_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeServantRepository implements ServantRepository {
  _FakeServantRepository(this.servants);

  final List<ServantProfile> servants;

  @override
  Stream<List<ServantProfile>> watchForService(String serviceId) =>
      Stream.value(servants);

  @override
  Future<void> refresh(String serviceId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeServiceRepository implements ServiceRepository {
  @override
  Future<List<Stage>> getStages(String serviceId) async => const [];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ServantProfile _profile({
  required String id,
  required String name,
  required String role,
}) {
  return ServantProfile(
    id: id,
    authUserId: 'auth-$id',
    name: name,
    role: role,
    serviceId: 'service-1',
    accountStatus: 'active',
  );
}

void main() {
  final targetServant = _profile(
    id: 'servant-target',
    name: 'خادم تجريبي',
    role: 'class_servant',
  );

  Future<void> pumpServantsPage(
    WidgetTester tester, {
    required ServantProfile currentProfile,
    bool isSuperAdmin = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          servantRepositoryProvider.overrideWithValue(
            _FakeServantRepository([targetServant]),
          ),
          serviceRepositoryProvider.overrideWithValue(_FakeServiceRepository()),
          currentServantProfileProvider.overrideWith(
            (ref) async => currentProfile,
          ),
          isSuperAdminProvider.overrideWithValue(isSuperAdmin),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ServantManagementPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('class_leader sees read-only list without add/edit/delete actions', (
    tester,
  ) async {
    await pumpServantsPage(
      tester,
      currentProfile: _profile(
        id: 'servant-1',
        name: 'أمين فصل',
        role: 'class_leader',
      ),
    );

    expect(find.text('خادم تجريبي'), findsOneWidget);
    expect(find.byKey(const Key('servants_add')), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
  });

  testWidgets('overall_leader sees add and action menu', (tester) async {
    await pumpServantsPage(
      tester,
      currentProfile: _profile(
        id: 'servant-2',
        name: 'أمين خدمة',
        role: 'overall_leader',
      ),
    );

    expect(find.text('خادم تجريبي'), findsOneWidget);
    expect(find.byKey(const Key('servants_add')), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
  });

  testWidgets('super admin sees add and action menu', (tester) async {
    await pumpServantsPage(
      tester,
      currentProfile: _profile(
        id: 'servant-3',
        name: 'مسؤول',
        role: 'class_leader',
      ),
      isSuperAdmin: true,
    );

    expect(find.text('خادم تجريبي'), findsOneWidget);
    expect(find.byKey(const Key('servants_add')), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
  });
}
