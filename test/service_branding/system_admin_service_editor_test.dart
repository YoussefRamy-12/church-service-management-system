import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/app/theme.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/database/database_provider.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/auth/presentation/system_admin_home_page.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/core/network/supabase_client_provider.dart';

class _RecordingServiceDetailsUpdater {
  String? serviceId;
  String? name;
  String? churchName;

  Future<void> call({
    required String serviceId,
    required String name,
    required String churchName,
  }) async {
    this.serviceId = serviceId;
    this.name = name;
    this.churchName = churchName;
  }
}
const _testServiceFeatureKeys = [
  'attendance',
  'follow_up',
  'reports',
  'weekly_prep',
  'spiritual_notebook',
  'export',
  'graduation',
  'points_store',
  'pos',
  'season_reset',
];

final _testServiceFeatureRegistry = ServiceFeatureRegistry([
  for (final key in _testServiceFeatureKeys)
    ServiceFeatureDescriptor(key: key, labelAr: key),
]);

void main() {
  testWidgets('system-admin editor delegates service changes to updateServiceDetails', (tester) async {
    final remote = _RecordingServiceDetailsUpdater();
    final database = AppDatabase.forTesting();
    addTearDown(database.close);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/rpc/get_service_features')) {
          return http.Response(
            jsonEncode([
              for (final key in [
                'attendance',
                'follow_up',
                'reports',
                'weekly_prep',
                'spiritual_notebook',
                'export',
                'graduation',
                'points_store',
                'pos',
                'season_reset',
              ])
                {'feature_key': key, 'enabled': true},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/services')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'service-1',
                'name': 'خدمة قديمة',
                'church_name': 'كنيسة قديمة',
                'meeting_start_time': '15:00:00',
              },
            ]),
            200,
            headers: {
              'content-type': 'application/json; charset=utf-8',
              'content-range': '0-0/1',
              'content-location': '/services',
            },
            request: request,
          );
        }
        return http.Response(
          '[]',
          200,
          headers: {
              'content-type': 'application/json; charset=utf-8',
              'content-range': '0-0/1',
              'content-location': '/services',
            },
          request: request,
        );
      }),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWithValue(client),
          appDatabaseProvider.overrideWithValue(database),
          serviceFeatureRegistryProvider.overrideWithValue(
            _testServiceFeatureRegistry,
          ),
          serviceDetailsUpdaterProvider.overrideWithValue(remote.call),
          currentSessionIdentityProvider.overrideWith(
            (ref) async => const SuperAdminIdentity(
              SystemAdminProfile(
                id: 'admin-1',
                authUserId: 'auth-1',
                status: 'active',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SystemAdminHomePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final editButton = find.byKey(const Key('admin_service_edit_service-1'));
    await tester.ensureVisible(editButton);
    await tester.tap(editButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('تعديل الخدمة'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'خدمة جديدة');
    await tester.enterText(find.byType(TextFormField).at(1), 'كنيسة جديدة');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(remote.serviceId, 'service-1');
    expect(remote.name, 'خدمة جديدة');
    expect(remote.churchName, 'كنيسة جديدة');
    expect(find.text('تم تعديل بيانات الخدمة ووحداتها.'), findsOneWidget);
  });
}
