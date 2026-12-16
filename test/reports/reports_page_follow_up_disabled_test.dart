import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/core/network/supabase_client_provider.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/reports/data/online_report_repository.dart';
import 'package:church_service_management_system/features/reports/data/supabase_report_repository.dart';
import 'package:church_service_management_system/features/reports/presentation/report_providers.dart';
import 'package:church_service_management_system/features/reports/presentation/reports_page.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';

class _EmptyServiceRepository implements ServiceRepository {
  @override
  Future<List<Stage>> getStages(String serviceId) async => [];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'reports page loads with zero follow-up counts when follow_up RLS denies reads',
    (tester) async {
      const registry = ServiceFeatureRegistry([
        attendanceFeature,
        followUpFeature,
        reportsFeature,
      ]);
      final flags = ServiceFeatureSnapshot.withFallbacks(
        values: const {
          'attendance': true,
          'reports': true,
          'follow_up': false,
        },
        registry: registry,
      );
      expect(flags.isEnabled('reports', registry), isTrue);
      expect(flags.isEnabled('follow_up', registry), isFalse);
      expect(
        serviceFeatureRedirectForPath(
          '/service/service-1/reports',
          registry,
          flags,
        ),
        isNull,
      );
      expect(
        serviceFeatureRedirectForPath(
          '/service/service-1/follow-up',
          registry,
          flags,
        ),
        '/service/service-1/dashboard?moduleDisabled=follow_up',
      );

      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/rpc/get_service_student_report_directory')) {
            return http.Response(
              jsonEncode([
                {
                  'membership_id': 'membership-1',
                  'student_id': 'student-1',
                  'student_name': 'تلميذ تجريبي',
                  'class_id': 'class-1',
                  'membership_status': 'active',
                  'enrollment_date': '2026-01-01',
                  'phone': null,
                },
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
          }
          if (path.endsWith('/follow_up_cases') ||
              path.endsWith('/follow_up_records')) {
            return http.Response(
              jsonEncode({
                'code': '42501',
                'details': null,
                'hint': null,
                'message': 'new row violates row-level security policy',
              }),
              403,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
          }
          if (path.endsWith('/stages')) {
            return http.Response(
              jsonEncode([
                {'id': 'stage-1', 'name': 'مرحلة تجريبية'},
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
          }
          if (path.endsWith('/classes')) {
            return http.Response(
              jsonEncode([
                {'id': 'class-1', 'stage_id': 'stage-1', 'name': 'فصل تجريبي'},
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
          }
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseClientProvider.overrideWithValue(client),
            serviceFeatureRegistryProvider.overrideWithValue(registry),
            serviceFeaturesProvider.overrideWith(
              (ref, serviceId) => Stream.value(flags),
            ),
            serviceRepositoryProvider.overrideWithValue(
              _EmptyServiceRepository(),
            ),
            reportUserScopeProvider.overrideWith(
              (ref, serviceId) async => const ReportUserScope(
                role: 'overall_leader',
                isServiceWide: true,
                stageId: null,
                classId: null,
                accessibleClassIds: null,
                accessibleStageIds: null,
              ),
            ),
            reportRepositoryProvider.overrideWithValue(
              OnlineReportRepository(SupabaseReportRepository(client)),
            ),
          ],
          child: const MaterialApp(
            home: ReportsPage(serviceId: 'service-1'),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('التقارير والإحصائيات'), findsOneWidget);

      await tester.tap(find.text('المتابعة'));
      await tester.pumpAndSettle();

      expect(find.text('إجمالي حالات الافتقاد'), findsOneWidget);
      expect(find.text('حالات معلقة'), findsNWidgets(2));
      final pendingStatus = find.ancestor(
        of: find.text('حالات معلقة').last,
        matching: find.byType(Column),
      ).first;
      expect(
        find.descendant(of: pendingStatus, matching: find.text('0')),
        findsOneWidget,
      );
      expect(find.textContaining('0 نشاط افتقادي منفذ'), findsOneWidget);
    },
  );
}
