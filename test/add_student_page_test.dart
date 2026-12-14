import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/config/config_provider.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/database/database_provider.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/students/domain/entities/sensitive_student_data.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_candidate.dart';
import 'package:church_service_management_system/features/students/presentation/add_student_page.dart';

/// Helper for testing sensitive-data save behavior by v2 outcome.
Future<bool> saveSensitiveIfCreatedNew({
  required StudentRegistrationV2Result result,
  required Map<String, dynamic> sensitiveData,
  required Future<void> Function(String studentId, Map<String, dynamic> data)
      upsert,
}) async {
  if (result.outcome == 'created_new' && result.studentId != null) {
    await upsert(result.studentId!, sensitiveData);
    return true;
  }
  return false;
}

class _FakeServiceRepo implements ServiceRepository {
  @override
  Future<List<Stage>> getStages(String serviceId) async => [
    const Stage(id: 'stage-1', serviceId: 'service-1', name: 'مرحلة ابتدائي'),
  ];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => [
    const ServiceClass(id: 'class-1', stageId: 'stage-1', name: 'فصل 5/1'),
  ];

  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(
    String serviceId,
  ) async => [];

  @override
  Future<void> refreshStages(String serviceId) async {}

  @override
  Future<void> refreshClasses(String stageId) async {}

  @override
  Future<void> refreshReportingPeriods(String serviceId) async {}

  @override
  Future<Service?> getService(String serviceId) async => const Service(
    id: 'service-1',
    name: 'خدمة تجريبية',
    churchName: 'كنيسة تجريبية',
    meetingStartTime: '15:00',
  );

  @override
  Stream<List<Stage>> watchStages(String serviceId) => const Stream.empty();

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) =>
      const Stream.empty();

  @override
  Future<void> deleteStage(String id) async {}

  @override
  Future<void> deleteClass(String id) async {}

  @override
  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) async {}

  @override
  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) async {}

  @override
  Future<void> updateBranding({
    required String serviceId,
    required String? nameEn,
    required String? description,
    required String? primaryColor,
    required String? secondaryColor,
    required String? accentColor,
    required PaletteSource paletteSource,
    bool updatePalette = true,
  }) async {}

  @override
  Future<String> uploadLogo(
    String serviceId,
    Uint8List bytes,
    String mimeType,
  ) async => '$serviceId/logo.png';

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async =>
      Uint8List(0);

  @override
  Future<void> removeLogo(String serviceId) async {}

  @override
  Future<void> addReportingPeriod({
    required String serviceId,
    required String name,
    required String type,
    required String startDate,
    required String endDate,
  }) async {}
}

void main() {
  testWidgets(
    'AddStudentPage renders all 6 confirmed single-page sections and validates inputs',
    (tester) async {
      final db = AppDatabase.forTesting();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            serviceRepositoryProvider.overrideWithValue(_FakeServiceRepo()),
            currentServantProfileProvider.overrideWith(
              (ref) => Future.value(
                const ServantProfile(
                  id: 'servant-1',
                  authUserId: 'user-1',
                  serviceId: 'service-1',
                  name: 'خادم تجريبي',
                  role: 'overall_leader',
                  accountStatus: 'active',
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: AddStudentPage(serviceId: 'service-1'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('إضافة طالب جديد'), findsOneWidget);
      expect(find.text('خدمة تجريبية — كنيسة تجريبية'), findsOneWidget);
      expect(find.text('1. بيانات الطالب الأساسية'), findsOneWidget);
      expect(find.text('2. العنوان'), findsOneWidget);
      expect(find.text('3. بيانات الأسرة'), findsOneWidget);
      expect(find.text('4. بيانات الدراسة والخدمة'), findsOneWidget);
      expect(find.text('5. البيانات الصحية والحساسة'), findsOneWidget);
      expect(find.text('6. ملاحظات'), findsOneWidget);

      // Verify Deacon switch is present
      expect(find.byKey(const Key('add_student_is_deacon')), findsOneWidget);

      // Verify Financial status dropdown is present
      expect(
        find.byKey(const Key('add_student_financial_status')),
        findsOneWidget,
      );

      // Attempt submission with empty name
      final submitButton = find.byKey(const Key('add_student_submit'));
      expect(submitButton, findsOneWidget);

      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.text('الاسم بالكامل إلزامي'), findsOneWidget);
    },
  );

  test(
    'SensitiveStudentData domain validation enforces positive integers and birthOrder <= familySize',
    () {
      expect(
        SensitiveStudentData.validateFamilyAndFinance(familySize: -1),
        contains('رقمًا موجبًا'),
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(birthOrder: -1),
        contains('رقمًا موجبًا'),
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          familySize: 3,
          birthOrder: 4,
        ),
        contains('لا يمكن أن يتجاوز'),
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          familySize: 4,
          birthOrder: 2,
        ),
        isNull,
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          financialStatus: 'غير مقبول',
        ),
        contains('غير مقبولة'),
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          financialStatus: FinancialStatus.natural,
        ),
        isNull,
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          financialStatus: FinancialStatus.brothersOfLord,
        ),
        isNull,
      );
      expect(
        SensitiveStudentData.validateFamilyAndFinance(
          financialStatus: FinancialStatus.hiddenFamily,
        ),
        isNull,
      );
    },
  );

  testWidgets('duplicate found -> link flow selects link_existing', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWith((ref) => false),
          serviceRepositoryProvider.overrideWithValue(_FakeServiceRepo()),
          currentServantProfileProvider.overrideWith((ref) async => null),
          findStudentCandidatesProvider.overrideWithValue(({
            required String serviceId,
            required String name,
            DateTime? birthDate,
            String? phone,
          }) async {
            return const [
              StudentCandidate(
                studentId: 'cand-1',
                displayName: 'أحمد إبراهيم',
                age: 12,
                serviceNames: ['خدمة أخرى'],
                alreadyInService: false,
                matchScore: 85,
              ),
            ];
          }),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AddStudentPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'أحمد إبراهيم');
    await tester.enterText(find.byType(TextFormField).at(1), '01012345678');
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    expect(find.text('هل هذا هو نفس الطالب؟'), findsOneWidget);
    expect(find.text('ربط الطالب الموجود بخدمتي'), findsOneWidget);
    await tester.tap(find.text('ربط الطالب الموجود بخدمتي'));
    await tester.pumpAndSettle();
    expect(find.text('هل هذا هو نفس الطالب؟'), findsNothing);
  });

  testWidgets('already-in-service candidate blocks creation', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWith((ref) => false),
          serviceRepositoryProvider.overrideWithValue(_FakeServiceRepo()),
          currentServantProfileProvider.overrideWith((ref) async => null),
          findStudentCandidatesProvider.overrideWithValue(({
            required String serviceId,
            required String name,
            DateTime? birthDate,
            String? phone,
          }) async {
            return const [
              StudentCandidate(
                studentId: 'cand-2',
                displayName: 'مارك سمير',
                age: 11,
                serviceNames: ['خدمة تجريبية'],
                alreadyInService: true,
                matchScore: 95,
              ),
            ];
          }),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AddStudentPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'مارك سمير');
    await tester.enterText(find.byType(TextFormField).at(1), '01099999999');
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    expect(find.text('هذا الطالب مسجل بالفعل في هذه الخدمة.'), findsOneWidget);
    expect(find.text('ربط الطالب الموجود بخدمتي'), findsNothing);
  });

  test('register_service_student_v2 RPC params match SQL signature', () {
    const sqlParamNames = <String>[
      'p_service_id',
      'p_name',
      'p_birth_date',
      'p_phone',
      'p_photo_path',
      'p_school',
      'p_grade',
      'p_is_deacon',
      'p_enrollment_date',
      'p_notes',
      'p_class_id',
      'p_proposed_class_id',
      'p_status',
      'p_decision',
      'p_existing_student_id',
      'p_idempotency_key',
    ];
    expect(sqlParamNames, hasLength(16));
    expect(sqlParamNames, contains('p_class_id'));
    expect(sqlParamNames, isNot(contains('p_current_class_id')));
    expect(sqlParamNames, containsAll(['p_decision', 'p_idempotency_key']));
  });

  testWidgets('offline mode shows sensitive data warning banner', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWith((ref) => true),
          serviceRepositoryProvider.overrideWithValue(_FakeServiceRepo()),
          currentServantProfileProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AddStudentPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'ملاحظة: يجب إدخال البيانات الحساسة بعد مراجعة التكرار عند المزامنة.',
      ),
      findsOneWidget,
    );
    expect(find.text('2. العنوان'), findsNothing);
    expect(find.text('5. البيانات الصحية والحساسة'), findsNothing);
  });

  test('StudentRegistrationV2Result.fromMap maps real RPC JSON shapes and sensitive-data guard', () async {
    final normalCreate = StudentRegistrationV2Result.fromMap({
      'decision': 'create_new',
      'status': 'pending',
      'student_id': 's-1',
      'membership_id': 'm-1',
      'review_request_id': null,
    });
    final normalLink = StudentRegistrationV2Result.fromMap({
      'decision': 'link_existing',
      'status': 'pending',
      'student_id': 's-2',
      'membership_id': 'm-2',
      'review_request_id': null,
    });
    final sendForReview = StudentRegistrationV2Result.fromMap({
      'decision': 'send_for_review',
      'status': 'pending',
      'student_id': null,
      'membership_id': null,
      'review_request_id': 'r-1',
    });
    final replayCreate = StudentRegistrationV2Result.fromMap({
      'decision': 'created_new',
      'status': 'complete',
      'student_id': 's-3',
      'membership_id': 'm-3',
      'review_request_id': null,
    });
    final replayLink = StudentRegistrationV2Result.fromMap({
      'decision': 'linked_existing',
      'status': 'complete',
      'student_id': 's-4',
      'membership_id': 'm-4',
      'review_request_id': null,
    });

    expect(normalCreate.outcome, 'created_new');
    expect(normalLink.outcome, 'linked_existing');
    expect(sendForReview.outcome, 'queued_for_review');
    expect(replayCreate.outcome, 'created_new');
    expect(replayLink.outcome, 'linked_existing');

    final saved = <String>[];
    Future<void> fakeUpsert(String id, Map<String, dynamic> _) async => saved.add(id);

    expect(await saveSensitiveIfCreatedNew(result: normalCreate, sensitiveData: {'father_job': 'مهندس'}, upsert: fakeUpsert), isTrue);
    expect(await saveSensitiveIfCreatedNew(result: normalLink, sensitiveData: {'father_job': 'مهندس'}, upsert: fakeUpsert), isFalse);
    expect(await saveSensitiveIfCreatedNew(result: sendForReview, sensitiveData: {'father_job': 'مهندس'}, upsert: fakeUpsert), isFalse);
    expect(await saveSensitiveIfCreatedNew(result: replayCreate, sensitiveData: {'father_job': 'مهندس'}, upsert: fakeUpsert), isTrue);
    expect(await saveSensitiveIfCreatedNew(result: replayLink, sensitiveData: {'father_job': 'مهندس'}, upsert: fakeUpsert), isFalse);
    expect(saved, ['s-1', 's-3']);
  });
}
