import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/export/export_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';
import 'package:church_service_management_system/features/weekly_prep/weekly_prep_module.dart';
import 'package:church_service_management_system/core/sync/sync_engine_provider.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_dashboard_page.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/students/domain/entities/sensitive_student_data.dart';
import 'package:church_service_management_system/features/students/domain/entities/student.dart';
import 'package:church_service_management_system/features/students/domain/repositories/student_repository.dart';
import 'package:church_service_management_system/features/students/presentation/student_providers.dart';

class _FakeServiceRepository implements ServiceRepository {
  _FakeServiceRepository({this.logoPath});
  final String? logoPath;
  @override
  Future<Service?> getService(String serviceId) async => Service(
        id: 'service-1',
        name: 'خدمة الفتيان',
        churchName: 'كنيسة العذراء',
        meetingStartTime: '18:00',
        logoPath: logoPath,
      );

  @override
  Future<List<Stage>> getStages(String serviceId) async => [
        const Stage(id: 'stage-1', serviceId: 'service-1', name: 'ابتدائي'),
      ];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => [
        const ServiceClass(id: 'class-1', stageId: 'stage-1', name: 'فصل 5/1'),
      ];

  @override
  Stream<List<Stage>> watchStages(String serviceId) => Stream.value([
        const Stage(id: 'stage-1', serviceId: 'service-1', name: 'ابتدائي'),
      ]);

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) => Stream.value([
        const ServiceClass(id: 'class-1', stageId: 'stage-1', name: 'فصل 5/1'),
      ]);

  @override
  Future<void> refreshStages(String serviceId) async {}

  @override
  Future<void> refreshClasses(String stageId) async {}

  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(
          String serviceId) async =>
      [];

  @override
  Future<void> refreshReportingPeriods(String serviceId) async {}

  @override
  Future<void> deleteStage(String id) async {}

  @override
  Future<void> deleteClass(String id) async {}

  @override
  Future<void> updateMeetingStartTime(
      {required String serviceId, required String meetingStartTime}) async {}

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

class _FakeStudentRepository implements StudentRepository {
  _FakeStudentRepository(this._students);
  final List<Student> _students;

  @override
  Stream<List<Student>> watchStudentsForService(String serviceId) =>
      Stream.value(_students);

  @override
  Stream<List<Student>> watchStudentsForClass(String classId) =>
      Stream.value(_students.where((s) => s.currentClassId == classId).toList());

  @override
  Future<void> refreshStudentsForService(String serviceId) async {}

  @override
  Future<void> refreshStudents(String classId) async {}

  @override
  Future<Student> approvePending(String studentId, {String? membershipId}) async =>
      _students.firstWhere((s) => s.id == studentId);

  @override
  Future<Student> assignClass(String studentId, String classId,
          {String? membershipId}) async =>
      _students.firstWhere((s) => s.id == studentId);

  @override
  Future<void> deleteStudent(String studentId, {String? membershipId}) async {}

  @override
  Future<SensitiveStudentData?> getSensitiveData(String studentId,
          {String? serviceId, String? identityServiceId}) async =>
      null;

  @override
  Future<Student> updateStudent({
    required String studentId,
    required String name,
    String? membershipId,
    DateTime? birthDate,
    String? phone,
    String? school,
    String? grade,
    bool? isDeacon,
    DateTime? enrollmentAt,
    String? photoPath,
    String? notes,
    SensitiveStudentData? sensitiveData,
  }) async =>
      _students.firstWhere((s) => s.id == studentId);
}

class _FakeSyncQueueRepository extends SyncQueueRepository {
  _FakeSyncQueueRepository(super.db, {this.conflictCount = 0})
      : super(enabled: false);

  final int conflictCount;

  @override
  Stream<int> watchCountByStatus(String status) =>
      Stream.value(status == 'conflict' ? conflictCount : 0);
}

class _TestBrandingReader implements ServiceBrandingReader {
  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) async* {
    yield null;
  }

  @override
  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  }) async => Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/XioAAAAASUVORK5CYII=',
  ));
}

const _featureRegistry = ServiceFeatureRegistry([
  attendanceFeature,
  followUpFeature,
  reportsFeature,
  weeklyPrepFeature,
  spiritualNotebookFeature,
  exportFeature,
  graduationFeature,
  pointsStoreFeature,
  pointsPosFeature,
  seasonResetFeature,
]);
const _allFeaturesEnabled = <String, bool>{
  'attendance': true,
  'follow_up': true,
  'reports': true,
  'weekly_prep': true,
  'spiritual_notebook': true,
  'export': true,
  'graduation': true,
  'points_store': true,
  'pos': true,
  'season_reset': true,
};

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting();
  });

  tearDown(() async {
    await database.close();
  });

  Widget createWidget({
    required String role,
    String? logoPath,
    bool isSuperAdmin = false,
    String? classId,
    List<Student>? students,
    int conflictCount = 0,
    Map<String, bool>? featureValues,
  }) {
    return ProviderScope(
      overrides: [
        serviceFeatureRegistryProvider.overrideWithValue(_featureRegistry),
        serviceFeaturesProvider.overrideWith(
          (ref, serviceId) => Stream.value(
            ServiceFeatureSnapshot(values: featureValues ?? _allFeaturesEnabled),
          ),
        ),
        serviceRepositoryProvider.overrideWithValue(_FakeServiceRepository(logoPath: logoPath)),
        serviceBrandingReaderProvider.overrideWithValue(_TestBrandingReader()),
        studentRepositoryProvider.overrideWithValue(
          _FakeStudentRepository(students ?? []),
        ),
        syncQueueRepositoryProvider.overrideWithValue(
          _FakeSyncQueueRepository(database, conflictCount: conflictCount),
        ),
        isSuperAdminProvider.overrideWith((ref) => isSuperAdmin),
        currentServantProfileProvider.overrideWith(
          (ref) => Future.value(
            ServantProfile(
              id: 'servant-1',
              authUserId: 'user-1',
              serviceId: 'service-1',
              name: 'خادم الاختبار',
              role: role,
              classId: classId,
              accountStatus: 'active',
            ),
          ),
        ),
      ],
      child: const MaterialApp(
        home: ServiceDashboardPage(serviceId: 'service-1'),
      ),
    );
  }

  testWidgets(
      'ServiceDashboardPage renders service identity and primary attendance CTA',
      (tester) async {
    await tester.pumpWidget(createWidget(role: 'overall_leader'));
    await tester.pumpAndSettle();

    expect(find.text('خدمة الفتيان'), findsOneWidget);
    expect(find.text('كنيسة العذراء'), findsOneWidget);
    expect(find.byKey(const Key('dashboard_attendance')), findsOneWidget);
    expect(find.text('تسجيل الحضور'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'dashboard hides disabled module shortcuts and attendance action',
      (tester) async {
    await tester.pumpWidget(
      createWidget(
        role: 'overall_leader',
        featureValues: {
          ..._allFeaturesEnabled,
          'attendance': false,
          'follow_up': false,
          'reports': false,
          'spiritual_notebook': false,
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_attendance')), findsNothing);
    expect(find.byKey(const Key('dashboard_follow_up')), findsNothing);
    expect(find.byKey(const Key('dashboard_reports')), findsNothing);
    expect(find.byKey(const Key('dashboard_notebook')), findsNothing);
    expect(find.byKey(const Key('dashboard_students')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ServiceDashboardPage renders role-scoped actions for overall_leader',
      (tester) async {
    await tester.pumpWidget(createWidget(role: 'overall_leader'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_students')), findsOneWidget);
    expect(find.byKey(const Key('dashboard_add_student')), findsOneWidget);
    expect(find.byKey(const Key('dashboard_reports')), findsOneWidget);
    expect(find.byKey(const Key('dashboard_servants')), findsOneWidget);
    expect(find.byKey(const Key('dashboard_add_servant')), findsNothing);
    await tester.dragUntilVisible(
      find.text('المراحل والفصول'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(find.text('المراحل والفصول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ServiceDashboardPage renders add_servant for super admin',
      (tester) async {
    await tester.pumpWidget(
      createWidget(role: 'overall_leader', isSuperAdmin: true),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_add_servant')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ServiceDashboardPage renders scoped view for class_servant and hides leadership controls',
      (tester) async {
    await tester.pumpWidget(
      createWidget(role: 'class_servant', classId: 'class-1'),
    );
    await tester.pumpAndSettle();

    // Scoped cards
    expect(find.byKey(const Key('class_servant_dashboard_scope')), findsOneWidget);
    expect(
        find.byKey(const Key('class_servant_students_overview')), findsOneWidget);

    // Leadership actions hidden
    expect(find.byKey(const Key('dashboard_reports')), findsNothing);
    expect(find.byKey(const Key('dashboard_servants')), findsNothing);
    expect(find.text('المراحل والفصول'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ServiceDashboardPage renders scoped view for class_leader and hides stage/class exploration',
      (tester) async {
    await tester.pumpWidget(
      createWidget(role: 'class_leader', classId: 'class-1'),
    );
    await tester.pumpAndSettle();

    // Scoped cards
    expect(find.byKey(const Key('class_servant_dashboard_scope')), findsOneWidget);
    expect(
        find.byKey(const Key('class_servant_students_overview')), findsOneWidget);

    // Stage/class exploration and leadership actions hidden
    expect(find.text('المراحل والفصول'), findsNothing);
    expect(find.byKey(const Key('dashboard_reports')), findsNothing);
    expect(find.byKey(const Key('dashboard_servants')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ServiceDashboardPage shows Needs attention card when pending approvals or unassigned students exist',
      (tester) async {
    final studentsWithAttention = [
      const Student(
        id: 's-1',
        serviceId: 'service-1',
        name: 'طالب بانتظار الاعتماد',
        approvalStatus: 'pending',
      ),
      const Student(
        id: 's-2',
        serviceId: 'service-1',
        name: 'طالب غير مسكن',
        approvalStatus: 'approved',
        currentClassId: null,
        proposedClassId: null,
      ),
    ];

    await tester.pumpWidget(
      createWidget(role: 'overall_leader', students: studentsWithAttention),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_needs_attention')), findsOneWidget);
    expect(find.text('يحتاج متابعة'), findsOneWidget);
    expect(find.textContaining('بانتظار الاعتماد'), findsWidgets);
    expect(find.textContaining('غير مسكن بفصل'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'ServiceDashboardPage hides Needs attention card when no items require attention',
      (tester) async {
    final cleanStudents = [
      const Student(
        id: 's-1',
        serviceId: 'service-1',
        name: 'طالب معتمد ومسكن',
        approvalStatus: 'approved',
        currentClassId: 'class-1',
      ),
    ];

    await tester.pumpWidget(
      createWidget(role: 'overall_leader', students: cleanStudents),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_needs_attention')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('dashboard keeps the original rounded-square church fallback', (
    tester,
  ) async {
    await tester.pumpWidget(createWidget(role: 'overall_leader'));
    await tester.pumpAndSettle();

    final icon = tester.widget<Icon>(find.byIcon(Icons.church_rounded));
    expect(icon.size, 26);
    final containerFinder = find.ancestor(
      of: find.byIcon(Icons.church_rounded),
      matching: find.byType(Container),
    ).first;
    final fallback = tester.widget<Container>(containerFinder);
    expect(tester.getSize(containerFinder), const Size(48, 48));
    final decoration = fallback.decoration! as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(12));
    expect(find.text('خ'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dashboard displays the service logo when one exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      createWidget(role: 'overall_leader', logoPath: 'service-1/logo.png'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.church_rounded), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

}
