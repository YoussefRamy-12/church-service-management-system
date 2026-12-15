import 'package:church_service_management_system/app/design/app_theme.dart';
import 'package:church_service_management_system/core/config/config_provider.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/database/database_provider.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/export/presentation/export_page.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeServiceRepository implements ServiceRepository {
  @override
  Future<List<Stage>> getStages(String serviceId) async => const [];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ServantProfile _profile({
  required String role,
  String? stageId,
  String? classId,
}) {
  return ServantProfile(
    id: 'servant-1',
    authUserId: 'user-1',
    name: 'Test Servant',
    role: role,
    serviceId: 'service-1',
    stageId: stageId,
    classId: classId,
    accountStatus: 'active',
  );
}

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting();
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> pumpExportPage(
    WidgetTester tester, {
    required ServantProfile profile,
    bool isSuperAdmin = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          offlineSyncEnabledProvider.overrideWithValue(true),
          serviceRepositoryProvider.overrideWithValue(_FakeServiceRepository()),
          currentServantProfileProvider.overrideWith((ref) async => profile),
          isSuperAdminProvider.overrideWithValue(isSuperAdmin),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ExportPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('denies class_leader at page level', (tester) async {
    await pumpExportPage(
      tester,
      profile: _profile(role: 'class_leader', classId: 'class-1'),
    );

    expect(find.text('لا تملك صلاحية الوصول'), findsOneWidget);
    expect(find.text('تصدير Excel'), findsNothing);
  });

  testWidgets('allows stage_leader to access export page', (tester) async {
    await pumpExportPage(
      tester,
      profile: _profile(role: 'stage_leader', stageId: 'stage-1'),
    );

    expect(find.text('لا تملك صلاحية الوصول'), findsNothing);
    expect(find.byType(ExportPage), findsOneWidget);
  });
}
