import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/core/network/supabase_client_provider.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/service/presentation/structure_settings_page.dart';

class _FakeServiceRepository extends Fake implements ServiceRepository {
  @override
  Stream<List<Stage>> watchStages(String serviceId) => Stream.value([
    Stage(id: 'stage-2', serviceId: serviceId, name: 'المرحلة الثانية'),
  ]);

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) =>
      Stream.value(const []);

  @override
  Future<void> refreshClasses(String stageId) async {}
}

class _FakePostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return Future<T>.value(null as T).then(onValue, onError: onError);
  }
}

class _FakeSupabaseQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeSupabaseQueryBuilder(this.onInsert);

  final void Function(Object values) onInsert;

  @override
  PostgrestFilterBuilder<dynamic> insert(
    Object values, {
    bool defaultToNull = true,
  }) {
    onInsert(values);
    return _FakePostgrestFilterBuilder<dynamic>();
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  String? lastTable;
  Map<String, dynamic>? lastInsertedPayload;

  @override
  SupabaseQueryBuilder from(String table) {
    lastTable = table;
    return _FakeSupabaseQueryBuilder((values) {
      lastInsertedPayload = Map<String, dynamic>.from(values as Map);
    });
  }
}

void main() {
  testWidgets(
    'creating a class in StructureSettingsPage sends explicit service_id',
    (tester) async {
      final fakeClient = _FakeSupabaseClient();
      final fakeRepo = _FakeServiceRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseClientProvider.overrideWithValue(fakeClient),
            serviceRepositoryProvider.overrideWithValue(fakeRepo),
            isSuperAdminProvider.overrideWithValue(true),
            currentServantProfileProvider.overrideWithValue(
              const AsyncValue.data(null),
            ),
          ],
          child: const MaterialApp(
            home: StructureSettingsPage(serviceId: 'service-2'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.text('المرحلة الثانية'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('إضافة فصل'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'فصل جديد');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(fakeClient.lastTable, 'classes');
      expect(fakeClient.lastInsertedPayload, isNotNull);
      expect(fakeClient.lastInsertedPayload!['service_id'], 'service-2');
      expect(fakeClient.lastInsertedPayload!['stage_id'], 'stage-2');
      expect(fakeClient.lastInsertedPayload!['name'], 'فصل جديد');
    },
  );
}
