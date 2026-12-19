import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/app/design/app_theme.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/students/domain/entities/sensitive_student_data.dart';
import 'package:church_service_management_system/features/students/domain/entities/student.dart';
import 'package:church_service_management_system/features/students/domain/repositories/student_repository.dart';
import 'package:church_service_management_system/features/students/presentation/student_details_page.dart';
import 'package:church_service_management_system/features/students/presentation/student_providers.dart';

class _FakeServiceRepo implements ServiceRepository {
  @override
  Future<Service?> getService(String serviceId) async => const Service(
    id: 'service-1',
    name: 'خدمة تجريبية',
    churchName: 'كنيسة تجريبية',
    meetingStartTime: '18:00',
  );

  @override
  Future<List<Stage>> getStages(String serviceId) async => const [
    Stage(id: 'stage-1', serviceId: 'service-1', name: 'ابتدائي'),
  ];

  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => const [
    ServiceClass(id: 'class-1', stageId: 'stage-1', name: 'فصل 5/1'),
  ];

  @override
  Stream<List<Stage>> watchStages(String serviceId) => Stream.value(const [
    Stage(id: 'stage-1', serviceId: 'service-1', name: 'ابتدائي'),
  ]);

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) => Stream.value(const [
    ServiceClass(id: 'class-1', stageId: 'stage-1', name: 'فصل 5/1'),
  ]);

  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(String serviceId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStudentRepo implements StudentRepository {
  bool failSensitiveRead = false;
  SensitiveStudentData? sensitiveResult;
  int updateCalls = 0;
  SensitiveStudentData? lastSensitiveUpdate;

  @override
  Future<SensitiveStudentData?> getSensitiveData(
    String studentId, {
    String? serviceId,
    String? identityServiceId,
  }) async {
    if (failSensitiveRead) throw StateError('read failed');
    return sensitiveResult;
  }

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
  }) async {
    updateCalls++;
    lastSensitiveUpdate = sensitiveData;
    return Student(
      id: studentId,
      membershipId: membershipId ?? 'membership-1',
      serviceId: 'service-1',
      name: name,
      phone: phone,
      school: school,
      grade: grade,
      approvalStatus: 'approved',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const approvedStudent = Student(
    id: 'student-1',
    membershipId: 'membership-1',
    serviceId: 'service-1',
    name: 'يوسف مينا',
    phone: '01012345678',
    approvalStatus: 'approved',
    currentClassId: 'class-1',
  );

  const pendingStudent = Student(
    id: 'student-2',
    membershipId: 'membership-2',
    serviceId: 'service-1',
    name: 'مارك بطرس',
    phone: '01098765432',
    approvalStatus: 'pending',
    proposedClassId: 'class-1',
  );

  const leaderProfile = ServantProfile(
    id: 'servant-1',
    authUserId: 'user-1',
    serviceId: 'service-1',
    name: 'أمين الخدمة',
    role: 'overall_leader',
    accountStatus: 'active',
  );

  Widget buildTestApp(Student student, {_FakeStudentRepo? repository}) {
    return ProviderScope(
      overrides: [
        currentServantProfileProvider.overrideWith(
          (ref) async => leaderProfile,
        ),
        isSuperAdminProvider.overrideWith((ref) => false),
        serviceRepositoryProvider.overrideWithValue(_FakeServiceRepo()),
        studentRepositoryProvider.overrideWithValue(repository ?? _FakeStudentRepo()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: StudentDetailsPage(student: student),
        ),
      ),
    );
  }

  testWidgets('approved student shows edit, overflow archive, header contact, and QR below basic data', (tester) async {
    await tester.pumpWidget(buildTestApp(approvedStudent));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('student_edit')), findsOneWidget);
    expect(find.byKey(const Key('student_approve')), findsNothing);
    expect(find.byKey(const Key('student_overflow_menu')), findsOneWidget);
    expect(find.text('أرشفة عضوية التلميذ'), findsNothing);

    // Header has call and WhatsApp quick actions (also shown in phone row)
    expect(find.byIcon(Icons.call_rounded), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.chat_rounded), findsAtLeastNWidgets(1));

    // Basic data appears above QR section
    final basicDataFinder = find.text('بيانات الطالب الأساسية');
    final qrFinder = find.text('رمز QR الخاص بالطالب');
    expect(basicDataFinder, findsOneWidget);
    final basicDataTop = tester.getTopLeft(basicDataFinder).dy;
    await tester.drag(basicDataFinder, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(qrFinder, findsOneWidget);
    expect(basicDataTop, lessThan(tester.getTopLeft(qrFinder).dy + 500));

    // Tap overflow menu to verify archive is inside
    await tester.tap(find.byKey(const Key('student_overflow_menu')));
    await tester.pumpAndSettle();
    expect(find.text('أرشفة عضوية التلميذ'), findsOneWidget);
  });


  testWidgets('successful empty sensitive read keeps missing-data labels', (tester) async {
    final repository = _FakeStudentRepo();
    await tester.pumpWidget(buildTestApp(approvedStudent, repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل البيانات'), findsNothing);
    expect(find.text('غير مسجل'), findsWidgets);
  });

  testWidgets('failed sensitive read displays load failure instead of missing data', (tester) async {
    final repository = _FakeStudentRepo()..failSensitiveRead = true;
    await tester.pumpWidget(buildTestApp(approvedStudent, repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل البيانات'), findsWidgets);
  });

  testWidgets('non-owner edit saves membership fields and shows confidential refusal', (tester) async {
    final repository = _FakeStudentRepo();
    const linkedStudent = Student(
      id: 'student-linked',
      membershipId: 'membership-linked',
      serviceId: 'service-1',
      identityServiceId: 'service-2',
      name: 'طالب مرتبط',
      approvalStatus: 'approved',
      currentClassId: 'class-1',
    );
    await tester.pumpWidget(buildTestApp(linkedStudent, repository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('student_edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(repository.updateCalls, 1);
    expect(repository.lastSensitiveUpdate, isNull);
    expect(
      find.text('بيانات الأسرة والعنوان مسجلة من خدمة أخرى ولا يمكن تعديلها من هنا'),
      findsOneWidget,
    );
  });

  testWidgets('pending student shows approve action for role that can approve', (tester) async {
    await tester.pumpWidget(buildTestApp(pendingStudent));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('student_approve')), findsOneWidget);
    expect(find.byKey(const Key('student_edit')), findsNothing);
  });
}

