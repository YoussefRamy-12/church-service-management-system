import 'dart:convert';

import 'package:church_service_management_system/core/config/config_provider.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/database/database_provider.dart';
import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/core/network/supabase_client_provider.dart';
import 'package:church_service_management_system/core/sync/sync_center_page.dart';
import 'package:church_service_management_system/core/sync/sync_conflict_page.dart';
import 'package:church_service_management_system/core/sync/sync_engine.dart';
import 'package:church_service_management_system/core/sync/sync_engine_provider.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/core/sync/sync_tours.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/features/attendance/presentation/attendance_class_picker_page.dart';
import 'package:church_service_management_system/features/attendance/presentation/attendance_providers.dart';
import 'package:church_service_management_system/features/attendance/presentation/attendance_session_page.dart';
import 'package:church_service_management_system/features/attendance/presentation/meeting_list_page.dart';
import 'package:church_service_management_system/features/attendance/presentation/meeting_providers.dart';
import 'package:church_service_management_system/features/attendance/presentation/meeting_schedules_page.dart';
import 'package:church_service_management_system/features/attendance/presentation/qr_scan_page.dart';
import 'package:church_service_management_system/features/attendance/presentation/tours/attendance_tours.dart';
import 'package:church_service_management_system/features/bonus_points/bonus_points.dart';
import 'package:church_service_management_system/features/bonus_points/presentation/tours/bonus_points_tours.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/auth/presentation/servant_registration_requests_page.dart';
import 'package:church_service_management_system/features/auth/presentation/session_gate.dart';
import 'package:church_service_management_system/features/auth/presentation/system_admin_home_page.dart';
import 'package:church_service_management_system/features/auth/presentation/tours/auth_admin_tours.dart';
import 'package:church_service_management_system/features/export/presentation/export_page.dart';
import 'package:church_service_management_system/features/export/presentation/tours/export_tours.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/activity_type.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/case_assignment.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/case_priority.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/case_status.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/follow_up_activity.dart';
import 'package:church_service_management_system/features/follow_up/domain/entities/follow_up_case.dart';
import 'package:church_service_management_system/features/follow_up/domain/repositories/follow_up_case_repository.dart';
import 'package:church_service_management_system/features/follow_up/presentation/follow_up_case_providers.dart';
import 'package:church_service_management_system/features/follow_up/presentation/follow_up_hub_page.dart';
import 'package:church_service_management_system/features/follow_up/presentation/pages/create_follow_up_case_page.dart';
import 'package:church_service_management_system/features/follow_up/presentation/pages/follow_up_case_details_page.dart';
import 'package:church_service_management_system/features/follow_up/presentation/tours/follow_up_tours.dart';
import 'package:church_service_management_system/features/help/help_page.dart';
import 'package:church_service_management_system/features/help/tours/help_tour.dart';
import 'package:church_service_management_system/features/reports/presentation/report_providers.dart';
import 'package:church_service_management_system/features/reports/presentation/reports_page.dart';
import 'package:church_service_management_system/features/reports/presentation/tours/reports_tours.dart';
import 'package:church_service_management_system/features/servants/presentation/servant_management_page.dart';
import 'package:church_service_management_system/features/servants/presentation/servant_providers.dart';
import 'package:church_service_management_system/features/servants/presentation/tours/servants_tours.dart';
import 'package:church_service_management_system/features/service/presentation/service_branding_page.dart';
import 'package:church_service_management_system/features/service/presentation/service_dashboard_page.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/service/presentation/service_settings_page.dart';
import 'package:church_service_management_system/features/service/presentation/stage_dashboard_page.dart';
import 'package:church_service_management_system/features/service/presentation/structure_settings_page.dart';
import 'package:church_service_management_system/features/service/presentation/system_settings_page.dart';
import 'package:church_service_management_system/features/service/presentation/tours/dashboard_tours.dart';
import 'package:church_service_management_system/features/service/presentation/tours/service_settings_tours.dart';
import 'package:church_service_management_system/features/settings/presentation/global_settings_page.dart';
import 'package:church_service_management_system/features/settings/presentation/tours/account_settings_tour.dart';
import 'package:church_service_management_system/features/spiritual_notebook/data/spiritual_notebook_repository.dart';
import 'package:church_service_management_system/features/spiritual_notebook/domain/weekly_period.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/spiritual_notebook_page.dart';
import 'package:church_service_management_system/features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import 'package:church_service_management_system/features/students/presentation/add_student_page.dart';
import 'package:church_service_management_system/features/students/presentation/class_students_page.dart';
import 'package:church_service_management_system/features/students/presentation/import_students_excel_page.dart';
import 'package:church_service_management_system/features/students/presentation/student_details_page.dart';
import 'package:church_service_management_system/features/students/presentation/student_providers.dart';
import 'package:church_service_management_system/features/students/presentation/students_page.dart';
import 'package:church_service_management_system/features/students/presentation/tours/students_tours.dart';
import 'package:church_service_management_system/features/weekly_prep/data/weekly_lesson_repository.dart';
import 'package:church_service_management_system/features/weekly_prep/domain/preparation_review.dart';
import 'package:church_service_management_system/features/weekly_prep/domain/preparation_status.dart';
import 'package:church_service_management_system/features/weekly_prep/domain/repositories/weekly_preparation_repository.dart';
import 'package:church_service_management_system/features/weekly_prep/domain/weekly_lesson.dart';
import 'package:church_service_management_system/features/weekly_prep/domain/weekly_preparation.dart';
import 'package:church_service_management_system/features/weekly_prep/presentation/tours/weekly_prep_tours.dart';
import 'package:church_service_management_system/features/weekly_prep/presentation/weekly_prep_page.dart';
import 'package:church_service_management_system/features/weekly_prep/presentation/weekly_prep_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../goldens/golden_test_helper.dart';

const allServiceRoles = <String>[
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'class_leader',
  'class_servant',
];

const leadershipRoles = <String>[
  'overall_leader',
  'overall_helper',
];

const reportRoles = <String>[
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'class_leader',
];

const servantsTourRoles = <String>[
  'overall_leader',
  'overall_helper',
  'class_leader',
];

/// Entry describing how to mount and validate a real screen and its [ScreenTour].
class TourScreenEntry {
  const TourScreenEntry({
    required this.screenId,
    required this.eligibleRoles,
    required this.routePath,
    required this.inAppShell,
    required this.mode,
    required this.resolveTour,
    required this.buildPage,
    this.selfHosted = false,
    this.extraOverrides,
    this.requiredMountedTargets = 1,
  });

  final String screenId;
  final List<String> eligibleRoles;
  final String routePath;
  final bool inAppShell;
  final bool selfHosted;
  final TourLaunchMode mode;
  final ScreenTour Function(String role) resolveTour;
  final Widget Function(String role) buildPage;
  final List<Override> Function(String role, SupabaseClient client)? extraOverrides;
  final int requiredMountedTargets;
}

ServantProfile profileForRole(String role) {
  return switch (role) {
    'overall_leader' => const ServantProfile(
        id: 'servant-ol',
        authUserId: 'user-ol',
        serviceId: goldenServiceId,
        name: 'أبانوب عادل',
        phone: '01223344556',
        role: 'overall_leader',
        accountStatus: 'active',
      ),
    'overall_helper' => const ServantProfile(
        id: 'servant-oh',
        authUserId: 'user-oh',
        serviceId: goldenServiceId,
        name: 'مارك سمير',
        phone: '01223344557',
        role: 'overall_helper',
        accountStatus: 'active',
      ),
    'stage_leader' => const ServantProfile(
        id: 'servant-sl',
        authUserId: 'user-sl',
        serviceId: goldenServiceId,
        name: 'مارتينا سمير',
        phone: '01098765432',
        role: 'stage_leader',
        stageId: goldenStageId,
        accountStatus: 'active',
      ),
    'class_leader' => const ServantProfile(
        id: 'servant-cl',
        authUserId: 'user-cl',
        serviceId: goldenServiceId,
        name: 'مينا عاطف',
        phone: '01112223344',
        role: 'class_leader',
        stageId: goldenStageId,
        classId: goldenClassId,
        accountStatus: 'active',
      ),
    'class_servant' => const ServantProfile(
        id: 'servant-cs',
        authUserId: 'user-cs',
        serviceId: goldenServiceId,
        name: 'بيشوي مجدي',
        phone: '01122334455',
        role: 'class_servant',
        stageId: goldenStageId,
        classId: goldenClassId,
        accountStatus: 'active',
      ),
    _ => goldenLeaderProfile,
  };
}

class _FakeConnectivity implements ConnectivityService {
  @override
  Future<bool> get isOnline async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeServiceBrandingReader implements ServiceBrandingReader {
  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) => Stream.value((
        serviceId: serviceId,
        name: 'خدمة الفتيان',
        logoPath: null,
        logoVersion: null,
        primaryColor: null,
        secondaryColor: null,
        accentColor: null,
      ));

  @override
  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  }) async =>
      Uint8List(0);
}

class _FakeSyncQueueWithConflict extends GoldenFakeSyncQueueRepository {
  _FakeSyncQueueWithConflict(super.database);

  @override
  Stream<List<SyncConflictItem>> watchConflicts() => Stream.value(const []);
}

class _FakeFollowUpCaseRepository implements FollowUpCaseRepository {
  @override
  Stream<List<FollowUpCase>> watchCasesForScope({
    required String serviceId,
    Set<String>? classIds,
    String? studentId,
  }) =>
      Stream.value(goldenFollowUpCases);

  @override
  Future<FollowUpCase?> getCaseById(String caseId) async =>
      goldenFollowUpCases.first;

  @override
  Future<FollowUpCase> createCase({
    required String serviceId,
    required String studentId,
    required String serviceStudentId,
    required String classId,
    required String title,
    String? description,
    required CasePriority priority,
    required String createdBy,
    String caseType = 'general',
    List<String> initialServantIds = const [],
  }) async =>
      goldenFollowUpCases.first;

  @override
  Future<FollowUpCase> updateCaseStatus({
    required String caseId,
    required CaseStatus newStatus,
    required String actorId,
    required String actorRole,
    String? note,
  }) async =>
      goldenFollowUpCases.first;

  @override
  Future<FollowUpCase> updateCasePriority({
    required String caseId,
    required CasePriority newPriority,
  }) async =>
      goldenFollowUpCases.first;

  @override
  Future<FollowUpCase> updateCaseDetails({
    required String caseId,
    required String title,
    String? description,
  }) async =>
      goldenFollowUpCases.first;

  @override
  Stream<List<CaseAssignment>> watchAssignmentsForCase(String caseId) =>
      Stream.value([
        CaseAssignment(
          id: 'assign-1',
          caseId: caseId,
          servantId: 'servant-ol',
          assignedBy: 'servant-ol',
          assignedAt: DateTime(2026, 11, 20),
          clientOperationId: 'op-assign-1',
          servantName: 'أبانوب عادل',
          servantRole: 'overall_leader',
        ),
      ]);

  @override
  Future<void> assignServants({
    required String caseId,
    required List<String> servantIds,
    required String assignedBy,
  }) async {}

  @override
  Future<void> removeAssignment({
    required String assignmentId,
    required String caseId,
    required String removedBy,
  }) async {}

  @override
  Stream<List<FollowUpActivity>> watchActivitiesForCase(String caseId) =>
      Stream.value(goldenFollowUpActivities);

  @override
  Stream<List<FollowUpActivity>> watchActivitiesForScope({
    required String serviceId,
    Set<String>? classIds,
    int limit = 50,
  }) =>
      Stream.value(goldenFollowUpActivities);

  @override
  Stream<List<FollowUpActivity>> watchActivitiesForStudent({
    required String serviceId,
    required String studentId,
  }) =>
      Stream.value(goldenFollowUpActivities);

  @override
  Future<FollowUpActivity> recordActivity({
    required String caseId,
    required ActivityType activityType,
    required String description,
    required String createdBy,
    required String activityDate,
  }) async =>
      goldenFollowUpActivities.first;
}

class _FakeSpiritualNotebookRepository extends SpiritualNotebookRepository {
  _FakeSpiritualNotebookRepository(super.client);

  @override
  Future<List<Map<String, dynamic>>> students(String serviceId) async => [
        {
          'id': 'membership-1',
          'membership_id': 'membership-1',
          'name': 'مينا فايز',
          'current_class_id': goldenClassId,
          'classes': {
            'id': goldenClassId,
            'name': 'فصل 5/1',
            'stages': {'name': 'ابتدائي'},
          },
        },
        {
          'id': 'membership-2',
          'membership_id': 'membership-2',
          'name': 'كيرلس يوسف',
          'current_class_id': goldenClassId,
          'classes': {
            'id': goldenClassId,
            'name': 'فصل 5/1',
            'stages': {'name': 'ابتدائي'},
          },
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> activities(String serviceId) async => [
        {
          'id': 'act-1',
          'name': 'قراءة الإنجيل',
          'description': 'قراءة يومية',
          'points': 3,
        },
        {
          'id': 'act-2',
          'name': 'الصلاة اليومية',
          'description': 'الالتزام بالصلاة',
          'points': 2,
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> submissions(String serviceId) async {
    final start = WeeklyPeriod.containing(DateTime.now()).start;
    final dateStr =
        '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
    return [
      {
        'student_id': 'membership-1',
        'period_start': dateStr,
        'total_points': 5,
        'bonus_points': 1,
        'submitted_at': DateTime.now().toIso8601String(),
      },
    ];
  }

  @override
  Future<Map<String, dynamic>?> settings(String serviceId) async => {
        'bonus_roles': [
          'overall_leader',
          'overall_helper',
          'stage_leader',
          'class_leader',
          'class_servant',
        ],
        'max_bonus_points': 5,
        'allow_zero_submissions': false,
      };
}

class _FakeManualBonusTourRepository implements ManualBonusRepository {
  _FakeManualBonusTourRepository(this.role);

  final String role;

  @override
  Future<ManualBonusAccess> getAccess(String serviceId) async =>
      ManualBonusAccess(
        role: role,
        isSuperAdmin: role == 'super_admin',
        isAllowedRole: true,
      );

  @override
  Future<List<ManualBonusStudent>> getStudents(String serviceId) async =>
      const [
        ManualBonusStudent(
          id: 'bonus-student-1',
          name: 'أحمد',
          membershipStatus: 'active',
          grade: 'الصف الخامس',
        ),
      ];

  @override
  Future<ManualBonusSettings> getSettings(String serviceId) async =>
      const ManualBonusSettings(
        bonusRoles: [
          'overall_leader',
          'overall_helper',
          'stage_leader',
          'class_leader',
          'class_servant',
        ],
        maxBonusPoints: 100,
      );

  @override
  Future<void> setSettings({
    required String serviceId,
    required List<String> bonusRoles,
    required int maxBonusPoints,
  }) async {}

  @override
  Future<ManualBonusAwardResult> award({
    required String serviceId,
    required String studentId,
    required int points,
    required String reason,
    required String operationId,
  }) async =>
      ManualBonusAwardResult(
        transactionId: 'bonus-award-1',
        newTotal: points,
        studentDisplayName: 'أحمد',
        createdAt: DateTime.utc(2026, 12, 17),
      );

  @override
  Future<ManualBonusAwardResult> reverse({
    required String serviceId,
    required String transactionId,
    required String operationId,
    required String reason,
  }) async =>
      ManualBonusAwardResult(
        transactionId: 'bonus-reversal-1',
        newTotal: 0,
        studentDisplayName: 'أحمد',
        createdAt: DateTime.utc(2026, 12, 17),
      );

  @override
  Future<ManualBonusHistory> getHistory({
    required String serviceId,
    required String studentId,
    int limit = 50,
    int offset = 0,
  }) async =>
      const ManualBonusHistory(transactions: [], currentTotal: 0);
}

class _FakeWeeklyLessonRepository extends WeeklyLessonRepository {
  _FakeWeeklyLessonRepository(super.client);

  @override
  Future<List<WeeklyLesson>> list(String serviceId) async {
    final now = DateTime.now().toUtc();
    final monday = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - DateTime.monday));
    final dateStr =
        '${monday.year.toString().padLeft(4, '0')}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
    return [
      WeeklyLesson(
        id: 'lesson-1',
        serviceId: serviceId,
        stageId: goldenStageId,
        weekStart: monday,
        storagePath: '$serviceId/$goldenStageId/$dateStr/lesson.pdf',
        fileName: 'درس داود وجليات.pdf',
        updatedAt: monday,
      ),
    ];
  }
}

class _FakeWeeklyPrepRepository implements WeeklyPreparationRepository {
  @override
  Future<WeeklyPreparation> getPreparation({
    required String lessonId,
    required String servantProfileId,
  }) async =>
      WeeklyPreparation(
        weeklyLessonId: lessonId,
        servantProfileId: servantProfileId,
        status: PreparationStatus.notSubmitted,
        updatedAt: DateTime(2026, 11, 20),
      );

  @override
  Future<WeeklyPreparation> submitPreparation({
    required String lessonId,
    required String servantProfileId,
  }) async =>
      WeeklyPreparation(
        weeklyLessonId: lessonId,
        servantProfileId: servantProfileId,
        status: PreparationStatus.submitted,
        updatedAt: DateTime(2026, 11, 20),
      );

  @override
  Future<WeeklyPreparation> resubmitPreparation({
    required String lessonId,
    required String servantProfileId,
  }) async =>
      WeeklyPreparation(
        weeklyLessonId: lessonId,
        servantProfileId: servantProfileId,
        status: PreparationStatus.submitted,
        updatedAt: DateTime(2026, 11, 20),
      );

  @override
  Future<void> reviewPreparation({
    required String lessonId,
    required String servantProfileId,
    required PreparationStatus action,
    String? note,
  }) async {}

  @override
  Future<List<PreparationReview>> getReviewHistory({
    required String lessonId,
    required String servantProfileId,
  }) async =>
      const [];

  @override
  Future<List<WeeklyPreparation>> listPreparationsForDashboard({
    required String serviceId,
    String? stageId,
    String? classId,
    DateTime? weekStart,
    PreparationStatus? statusFilter,
  }) async =>
      [
        WeeklyPreparation(
          weeklyLessonId: 'lesson-1',
          servantProfileId: 'servant-cs',
          status: PreparationStatus.submitted,
          servantName: 'بيشوي مجدي',
          updatedAt: DateTime(2026, 11, 20),
        ),
      ];

  @override
  Future<Map<PreparationStatus, int>> getStatusCounts({
    required String serviceId,
    String? stageId,
    DateTime? weekStart,
  }) async =>
      const {
        PreparationStatus.submitted: 1,
        PreparationStatus.approved: 2,
      };

  @override
  Stream<void> watchChanges({required String serviceId}) =>
      const Stream.empty();
}

/// Creates a mocked [SupabaseClient] returning realistic rows for REST tables.
SupabaseClient createTourMockSupabaseClient() {
  return SupabaseClient(
    'http://localhost:54321',
    'tour-validation-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final path = request.url.path;
      dynamic body = const <dynamic>[];
      if (path.endsWith('/services')) {
        body = [
          {
            'id': goldenServiceId,
            'name': 'خدمة الفتيان',
            'church_name': 'كنيسة العذراء',
            'meeting_start_time': '18:00:00',
            'is_active': true,
          },
        ];
      } else if (path.endsWith('/servant_registration_requests')) {
        body = [
          {
            'id': 'req-1',
            'auth_user_id': 'pending-user-1',
            'full_name': 'تومـاس جرجس',
            'name': 'تومـاس جرجس',
            'email': 'thomas@example.com',
            'phone': '01299887766',
            'birth_date': '2000-01-15',
            'work_study': 'مهندس',
            'status': 'pending',
            'created_at': '2026-11-20T10:00:00Z',
          },
        ];
      } else if (path.endsWith('/meeting_schedules')) {
        body = [
          {
            'id': 'schedule-1',
            'service_id': goldenServiceId,
            'name': 'اجتماع مدارس الأحد',
            'frequency': 'weekly',
            'weekday': 5,
            'month_day': 1,
            'start_time': '18:00:00',
            'early_attendance_minutes': 15,
            'is_active': true,
          },
        ];
      } else if (path.endsWith('/stages')) {
        body = [
          {'id': goldenStageId, 'service_id': goldenServiceId, 'name': 'ابتدائي'},
        ];
      } else if (path.endsWith('/classes')) {
        body = [
          {'id': goldenClassId, 'stage_id': goldenStageId, 'name': 'فصل 5/1'},
        ];
      } else if (path.endsWith('/servant_profiles')) {
        body = [
          {
            'id': 'servant-ol',
            'auth_user_id': 'user-ol',
            'service_id': goldenServiceId,
            'name': 'أبانوب عادل',
            'role': 'overall_leader',
            'account_status': 'active',
          },
        ];
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: const {
          'content-type': 'application/json; charset=utf-8',
          'content-range': '0-0/1',
        },
        request: request,
      );
    }),
  );
}

void installMockPlatformChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final channel in const [
    'dev.steenbakker.mobile_scanner/scanner/method',
    'dev.steenbakker.mobile_scanner/scanner/event',
    'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
  ]) {
    messenger.setMockMethodCallHandler(
      MethodChannel(channel),
      (call) async {
        if (call.method == 'start') {
          return <String, dynamic>{
            'textureId': 1,
            'size': <String, dynamic>{'width': 390.0, 'height': 844.0},
            'numberOfCameras': 1,
            'currentTorchState': 0,
          };
        }
        return null;
      },
    );
  }
}

/// Base provider overrides suitable for pumping any screen for [role].
List<Override> buildBaseTourOverrides({
  required String role,
  required AppDatabase db,
  required SupabaseClient supabaseClient,
}) {
  final isSuperAdmin = role == 'super_admin';
  final profile = isSuperAdmin ? null : profileForRole(role);
  final SessionIdentity identity = isSuperAdmin
      ? const SuperAdminIdentity(
          SystemAdminProfile(
            id: 'admin-1',
            authUserId: 'admin-user-1',
            status: 'active',
          ),
        )
      : ServantIdentity(profile!);

  final syncQueue = _FakeSyncQueueWithConflict(db);
  final syncEngine = SyncEngine(
    queue: syncQueue,
    transport: GoldenNoopTransport(),
    enabled: false,
  );

  return [
    offlineSyncEnabledProvider.overrideWithValue(false),
    connectivityServiceProvider.overrideWithValue(_FakeConnectivity()),
    supabaseClientProvider.overrideWithValue(supabaseClient),
    serviceRepositoryProvider.overrideWithValue(GoldenFakeServiceRepository()),
    studentRepositoryProvider.overrideWithValue(GoldenFakeStudentRepository()),
    attendanceRepositoryProvider.overrideWithValue(
      GoldenFakeAttendanceRepository(),
    ),
    meetingRepositoryProvider.overrideWithValue(GoldenFakeMeetingRepository()),
    servantRepositoryProvider.overrideWithValue(GoldenFakeServantRepository()),
    authRepositoryProvider.overrideWithValue(GoldenFakeAuthRepository()),
    followUpCaseRepositoryProvider.overrideWithValue(
      _FakeFollowUpCaseRepository(),
    ),
    serviceBrandingReaderProvider.overrideWithValue(
      _FakeServiceBrandingReader(),
    ),
    serviceBrandingAccessProvider(goldenServiceId).overrideWith(
      (ref) async => !isSuperAdmin
          ? (role == 'overall_leader' || role == 'overall_helper')
          : true,
    ),
    serviceDetailsUpdaterProvider.overrideWithValue(
      ({required serviceId, required name, required churchName}) async {},
    ),
    currentServantProfileProvider.overrideWith((_) async => profile),
    currentSessionIdentityProvider.overrideWith((_) async => identity),
    isSuperAdminProvider.overrideWithValue(isSuperAdmin),
    syncQueueRepositoryProvider.overrideWithValue(syncQueue),
    syncEngineProvider.overrideWithValue(syncEngine),
    appDatabaseProvider.overrideWithValue(db),
  ];
}

/// Explicit exclusions matching [tour_launch_coverage_test.dart].
const Set<String> tourCatalogExclusions = <String>{
  'shell',
  'spiritual_notebook_settings',
};

/// Complete catalog of all 34 live [ScreenTour]s in the application.
final List<TourScreenEntry> tourScreenCatalog = <TourScreenEntry>[
  TourScreenEntry(
    screenId: 'dashboard',
    eligibleRoles: ['super_admin', ...allServiceRoles],
    routePath: '/service/$goldenServiceId/dashboard',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 2,
    resolveTour: (role) => dashboardTourForRole(role)!,
    buildPage: (_) => const ServiceDashboardPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'stage_dashboard',
    eligibleRoles: ['overall_leader', 'overall_helper', 'stage_leader'],
    routePath: '/service/$goldenServiceId/stage/$goldenStageId',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => stageDashboardTour,
    buildPage: (_) => const StageDashboardPage(
      serviceId: goldenServiceId,
      stageId: goldenStageId,
    ),
  ),
  TourScreenEntry(
    screenId: 'class_dashboard',
    eligibleRoles: allServiceRoles,
    routePath:
        '/service/$goldenServiceId/stage/$goldenStageId/class/$goldenClassId',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => classDashboardTour,
    buildPage: (_) => const ClassDashboardPage(
      serviceId: goldenServiceId,
      stageId: goldenStageId,
      classId: goldenClassId,
    ),
  ),
  TourScreenEntry(
    screenId: 'students',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/students',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 3,
    resolveTour: (role) => StudentsTours.studentsTour(canAdd: true),
    buildPage: (_) => const StudentsPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'class_students',
    eligibleRoles: allServiceRoles,
    routePath: '/class-students',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => StudentsTours.classStudentsTour(),
    buildPage: (_) => const ClassStudentsPage(
      classId: goldenClassId,
      className: 'فصل 5/1',
      serviceId: goldenServiceId,
    ),
  ),
  TourScreenEntry(
    screenId: 'add_student',
    eligibleRoles: allServiceRoles,
    routePath: '/add-student',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => StudentsTours.addStudentTour(),
    buildPage: (_) => const AddStudentPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'student_details',
    eligibleRoles: allServiceRoles,
    routePath: '/student-details',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (role) => StudentsTours.studentDetailsTour(
      canEdit: true,
      canApprove: false,
    ),
    buildPage: (_) => StudentDetailsPage(
      student: goldenStudentsList.first.copyWith(membershipId: 'membership-1'),
    ),
  ),
  TourScreenEntry(
    screenId: 'import_students_excel',
    eligibleRoles: allServiceRoles,
    routePath: '/import-students-excel',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => StudentsTours.importStudentsExcelTour(),
    buildPage: (_) =>
        const ImportStudentsExcelPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'attendance_meeting_list',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/attendance',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 2,
    resolveTour: meetingListTourForRole,
    buildPage: (_) => const MeetingListPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'attendance_class_picker',
    eligibleRoles: const ['overall_leader', 'overall_helper', 'stage_leader'],
    routePath: '/service/$goldenServiceId/attendance/class-picker/$goldenMeetingId',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => attendanceClassPickerTour,
    buildPage: (_) => const AttendanceClassPickerPage(
      serviceId: goldenServiceId,
      meetingId: goldenMeetingId,
    ),
  ),
  TourScreenEntry(
    screenId: 'attendance_session',
    eligibleRoles: allServiceRoles,
    routePath:
        '/service/$goldenServiceId/attendance/session/$goldenMeetingId/$goldenClassId',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => attendanceSessionTour,
    buildPage: (_) => const AttendanceSessionPage(
      serviceId: goldenServiceId,
      meetingId: goldenMeetingId,
      classId: goldenClassId,
      recordedBy: 'servant-1',
    ),
  ),
  TourScreenEntry(
    screenId: 'attendance_qr_scan',
    eligibleRoles: allServiceRoles,
    routePath: '/qr-scan',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => qrScanTour,
    buildPage: (role) => QrScanPage(
      students: goldenStudentsList,
      presentStudentIds: const {'student-1'},
      onCheckIn: (_) async => true,
      tourRole: role,
    ),
  ),
  TourScreenEntry(
    screenId: 'attendance_meeting_schedules',
    eligibleRoles: leadershipRoles,
    routePath: '/service/$goldenServiceId/settings/meetings',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => meetingSchedulesTour,
    buildPage: (_) => const MeetingSchedulesPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'follow_up_hub',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/follow-up',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 3,
    resolveTour: (_) => followUpHubTour,
    buildPage: (_) => const FollowUpHubPage(serviceId: goldenServiceId),
    extraOverrides: (_, _) => [
      followUpStudentItemsProvider(goldenServiceId).overrideWith(
        (ref) async => goldenFollowUpStudentItems,
      ),
      followUpCasesInScopeProvider(goldenServiceId).overrideWith(
        (ref) => Stream.value(goldenFollowUpCases),
      ),
      followUpActivitiesInScopeProvider(goldenServiceId).overrideWith(
        (ref) => Stream.value(goldenFollowUpActivities),
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'follow_up_create',
    eligibleRoles: allServiceRoles,
    routePath: '/follow-up/create',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: createFollowUpCaseTourForRole,
    buildPage: (_) => const CreateFollowUpCasePage(serviceId: goldenServiceId),
    extraOverrides: (_, _) => [
      followUpStudentItemsProvider(goldenServiceId).overrideWith(
        (ref) async => goldenFollowUpStudentItems,
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'follow_up_details',
    eligibleRoles: allServiceRoles,
    routePath: '/follow-up/details',
    inAppShell: false,
    selfHosted: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => followUpCaseDetailsTour,
    buildPage: (_) => const FollowUpCaseDetailsPage(
      serviceId: goldenServiceId,
      caseId: 'case-1',
    ),
  ),
  TourScreenEntry(
    screenId: 'bonus_points',
    eligibleRoles: ['super_admin', ...allServiceRoles],
    routePath: '/service/$goldenServiceId/bonus-points',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: bonusPointsTourForRole,
    buildPage: (role) => ProviderScope(
      overrides: [
        manualBonusRepositoryProvider.overrideWithValue(
          _FakeManualBonusTourRepository(role),
        ),
        manualBonusAccessProvider(goldenServiceId).overrideWith(
          (ref) async => ManualBonusAccess(
            role: role,
            isSuperAdmin: role == 'super_admin',
            isAllowedRole: true,
          ),
        ),
      ],
      child: const ManualBonusPage(serviceId: goldenServiceId),
    ),
  ),
  TourScreenEntry(
    screenId: 'spiritual_notebook',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/spiritual-notebook',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 2,
    resolveTour: spiritualNotebookTourForRole,
    buildPage: (_) => const SpiritualNotebookPage(serviceId: goldenServiceId),
    extraOverrides: (_, client) => [
      spiritualNotebookRepositoryProvider.overrideWithValue(
        _FakeSpiritualNotebookRepository(client),
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'spiritual_notebook_student',
    eligibleRoles: allServiceRoles,
    routePath:
        '/service/$goldenServiceId/spiritual-notebook/student/membership-2',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => spiritualNotebookStudentTour,
    buildPage: (_) => const SpiritualNotebookStudentPage(
      serviceId: goldenServiceId,
      membershipId: 'membership-2',
      studentIds: ['membership-1', 'membership-2'],
      studentIndex: 1,
    ),
    extraOverrides: (_, client) => [
      spiritualNotebookRepositoryProvider.overrideWithValue(
        _FakeSpiritualNotebookRepository(client),
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'weekly_prep',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/prep',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 2,
    resolveTour: weeklyPrepTourForRole,
    buildPage: (_) => const WeeklyPrepPage(serviceId: goldenServiceId),
    extraOverrides: (_, client) => [
      weeklyLessonRepositoryProvider.overrideWithValue(
        _FakeWeeklyLessonRepository(client),
      ),
      weeklyPreparationRepositoryProvider.overrideWithValue(
        _FakeWeeklyPrepRepository(),
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'reports',
    eligibleRoles: reportRoles,
    routePath: '/service/$goldenServiceId/reports',
    inAppShell: true,
    mode: TourLaunchMode.automatic,
    requiredMountedTargets: 3,
    resolveTour: (_) => reportsTour,
    buildPage: (_) => const ReportsPage(serviceId: goldenServiceId),
    extraOverrides: (role, _) => [
      reportUserScopeProvider(goldenServiceId).overrideWith(
        (ref) async => ReportUserScope(
          role: role,
          isServiceWide: role == 'overall_leader' || role == 'overall_helper',
          stageId: role == 'stage_leader' ? goldenStageId : null,
          classId: role == 'class_leader' ? goldenClassId : null,
          accessibleClassIds:
              role == 'class_leader' ? const {goldenClassId} : null,
          accessibleStageIds:
              role == 'stage_leader' ? const {goldenStageId} : null,
        ),
      ),
      reportFilterProvider.overrideWith(GoldenFixedReportFilterNotifier.new),
      reportsAnalyticsProvider(goldenServiceId).overrideWith(
        (ref) async => goldenServiceReport,
      ),
    ],
  ),
  TourScreenEntry(
    screenId: 'servants',
    eligibleRoles: servantsTourRoles,
    routePath: '/service/$goldenServiceId/servants',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: servantsTourForRole,
    buildPage: (_) => const ServantManagementPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'export',
    eligibleRoles: leadershipRoles,
    routePath: '/service/$goldenServiceId/export',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => exportTour,
    buildPage: (_) => const ExportPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'graduation',
    eligibleRoles: leadershipRoles,
    routePath: '/service/$goldenServiceId/graduation',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => graduationTour,
    buildPage: (_) =>
        const ExportPage(serviceId: goldenServiceId, graduationOnly: true),
  ),
  TourScreenEntry(
    screenId: 'service_settings',
    eligibleRoles: const ['overall_leader'],
    routePath: '/service/$goldenServiceId/settings',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => serviceSettingsTour,
    buildPage: (_) => const ServiceSettingsPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'structure_settings',
    eligibleRoles: leadershipRoles,
    routePath: '/service/$goldenServiceId/settings/structure',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => structureSettingsTour,
    buildPage: (_) => const StructureSettingsPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'service_branding',
    eligibleRoles: leadershipRoles,
    routePath: '/service/$goldenServiceId/settings/branding',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => serviceBrandingTour,
    buildPage: (_) => const ServiceBrandingPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'system_settings',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/settings/system',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => systemSettingsTour,
    buildPage: (_) => const SystemSettingsPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'account_settings',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/my-settings',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => accountSettingsTour,
    buildPage: (_) => const GlobalSettingsPage(serviceId: goldenServiceId),
  ),
  TourScreenEntry(
    screenId: 'help',
    eligibleRoles: allServiceRoles,
    routePath: '/service/$goldenServiceId/help',
    inAppShell: true,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => helpTour,
    buildPage: (_) => const HelpPage(),
  ),
  TourScreenEntry(
    screenId: 'session_gate',
    eligibleRoles: const ['overall_leader'],
    routePath: '/session',
    inAppShell: false,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => sessionGateTour,
    buildPage: (_) => ProviderScope(
      overrides: [
        currentSessionIdentityProvider.overrideWith(
          (_) async => MultiServiceServantIdentity([
            profileForRole('overall_leader'),
            const ServantProfile(
              id: 'servant-other',
              authUserId: 'user-ol',
              serviceId: 'service-2',
              name: 'أبانوب عادل',
              role: 'overall_leader',
              accountStatus: 'active',
            ),
          ]),
        ),
      ],
      child: const SessionGate(),
    ),
  ),
  TourScreenEntry(
    screenId: 'system_admin_home',
    eligibleRoles: const ['super_admin'],
    routePath: '/admin',
    inAppShell: false,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => systemAdminHomeTour,
    buildPage: (_) => const SystemAdminHomePage(),
  ),
  TourScreenEntry(
    screenId: 'servant_registration_requests',
    eligibleRoles: const ['super_admin'],
    routePath: '/admin/servant-registrations',
    inAppShell: false,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => servantRegistrationRequestsTour,
    buildPage: (_) => const ServantRegistrationRequestsPage(),
  ),
  TourScreenEntry(
    screenId: 'sync_center',
    eligibleRoles: const ['overall_leader'],
    routePath: '/sync',
    inAppShell: false,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => syncCenterTour,
    buildPage: (_) => const SyncCenterPage(),
  ),
  TourScreenEntry(
    screenId: 'sync_conflicts',
    eligibleRoles: const ['overall_leader'],
    routePath: '/sync/conflicts',
    inAppShell: false,
    mode: TourLaunchMode.prompt,
    resolveTour: (_) => syncConflictTour,
    buildPage: (_) => const SyncConflictPage(),
  ),
];
