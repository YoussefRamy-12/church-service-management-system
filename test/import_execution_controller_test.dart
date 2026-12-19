import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_candidate.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_import_registration.dart';
import 'package:church_service_management_system/features/students/domain/entities/linked_student_sensitive_merge_result.dart';
import 'package:church_service_management_system/features/students/services/excel_student_import_service.dart';
import 'package:church_service_management_system/features/students/services/import_execution_controller.dart';

class FakeImportRepository implements ImportExecutionRepository {
  int registerCalls = 0;
  int sensitiveCalls = 0;
  int mergeCalls = 0;
  final List<Map<String, dynamic>> mergedData = [];
  bool failMerge = false;
  List<String> filledColumns = const ['father_job'];
  final List<String> keys = [];
  final Set<String> failingNames = {};
  bool failSensitive = false;
  bool pending = false;
  StudentImportOutcome outcome = StudentImportOutcome.createdNew;

  @override
  Future<StudentImportRegistrationResult> registerServiceStudentV3({
    required String serviceId,
    required StudentRegistrationDecision decision,
    required String name,
    required DateTime birthDate,
    required String grade,
    required DateTime enrollmentDate,
    required String idempotencyKey,
    required String classId,
    String? existingStudentId,
    String? phone,
    String? photoPath,
    String? school,
    bool isDeacon = false,
    String status = 'active',
    String? proposedClassId,
    String? notes,
    String? importRunId,
  }) async {
    registerCalls++;
    keys.add(idempotencyKey);
    if (failingNames.contains(name)) {
      throw const StudentImportRegistrationException(StudentImportErrorCode.possibleDuplicate);
    }
    final selectedOutcome = decision == StudentRegistrationDecision.linkExisting
        ? StudentImportOutcome.linkedExisting
        : decision == StudentRegistrationDecision.sendForReview
            ? StudentImportOutcome.sentForReview : outcome;
    return StudentImportRegistrationResult(
      outcome: selectedOutcome,
      membershipStatus: pending ? StudentImportMembershipStatus.pending : StudentImportMembershipStatus.active,
      studentId: 'id-$name',
      membershipId: 'membership-$name',
      effectiveClassId: 'class-1',
    );
  }

  @override
  Future<void> upsertStudentSensitiveData(String studentId, Map<String, dynamic> data) async {
    sensitiveCalls++;
    if (failSensitive) throw StateError('sensitive write failed');
  }

  @override
  Future<LinkedStudentSensitiveMergeResult> mergeLinkedStudentSensitiveData(
    String serviceId,
    String membershipId,
    Map<String, dynamic> data,
  ) async {
    mergeCalls++;
    mergedData.add(Map<String, dynamic>.from(data));
    if (failMerge) throw StateError('sensitive merge failed');
    return LinkedStudentSensitiveMergeResult(
      created: false,
      filledColumns: filledColumns,
      skippedColumns: const [],
    );
  }
}

ParsedStudentRow row(int number, {bool valid = true, String? name, Map<String, dynamic>? sensitiveData}) => ParsedStudentRow(
  rowNumber: number,
  name: name ?? 'طالب $number',
  birthDate: DateTime(2014, 3, 1),
  grade: 'الخامس',
  sensitiveData: sensitiveData ?? const {'father_job': 'مهندس'},
  errors: valid ? const [] : const ['تاريخ الميلاد غير صالح'],
);

Map<int, StudentRegistrationDecision> createDecisions(Iterable<ParsedStudentRow> rows) =>
    {for (final r in rows) r.rowNumber: StudentRegistrationDecision.createNew};

void main() {
  const controller = ImportExecutionController();

  test('15 rows: 13 created, 2 validation errors, 13 sensitive upserts and reconciled', () async {
    final rows = [for (var i = 1; i <= 13; i++) row(i), row(14, valid: false), row(15, valid: false)];
    final fake = FakeImportRepository();
    final summary = await controller.execute(
      rows: rows, decisions: createDecisions(rows.take(13)),
      candidateIds: const {}, skippedRows: {}, alreadyInServiceRows: {},
      lookupFailures: const {}, serviceId: 'service', classId: 'class-1',
      importRunId: 'run-a', repository: fake,
    );
    expect(summary.created, hasLength(13));
    expect(summary.validationErrors, hasLength(2));
    expect(fake.registerCalls, 13);
    expect(fake.sensitiveCalls, 13);
    expect(fake.mergeCalls, 0);
    expect(summary.isReconciled, isTrue);
  });

  test('13 linked existing rows never write shared sensitive data', () async {
    final rows = [for (var i = 1; i <= 13; i++) row(i)];
    final fake = FakeImportRepository();
    final summary = await controller.execute(
      rows: rows,
      decisions: {for (final r in rows) r.rowNumber: StudentRegistrationDecision.linkExisting},
      candidateIds: {for (final r in rows) r.rowNumber: 'global-${r.rowNumber}'},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'run-link',
      repository: fake,
    );
    expect(summary.linked, hasLength(13));
    expect(fake.registerCalls, 13);
    expect(fake.sensitiveCalls, 0);
    expect(fake.mergeCalls, 13);
    expect(summary.isReconciled, isTrue);
  });

  test('linked-existing merge sends only non-empty values and never upserts', () async {
    final rows = [row(1, sensitiveData: const {
      'father_job': '  مهندس  ',
      'mother_name': '   ',
      'medical_notes': null,
      'financial_status': 'طبيعي',
    })];
    final fake = FakeImportRepository()..filledColumns = const ['father_job', 'financial_status'];
    final summary = await controller.execute(
      rows: rows,
      decisions: const {1: StudentRegistrationDecision.linkExisting},
      candidateIds: const {1: 'global-1'},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'merge-values',
      repository: fake,
    );
    expect(fake.mergeCalls, 1);
    expect(fake.sensitiveCalls, 0);
    expect(fake.mergedData.single, {
      'father_job': '  مهندس  ',
      'financial_status': 'طبيعي',
    });
    expect(summary.linked.single.message, 'تم دمج بيانات الطالب: 2 حقول');
  });

  test('linked-existing merge with no filled columns reports existing data', () async {
    final rows = [row(1)];
    final fake = FakeImportRepository()..filledColumns = const [];
    final summary = await controller.execute(
      rows: rows,
      decisions: const {1: StudentRegistrationDecision.linkExisting},
      candidateIds: const {1: 'global-1'},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'merge-empty',
      repository: fake,
    );
    expect(summary.linked.single.message, 'بيانات الطالب موجودة بالفعل');
    expect(fake.sensitiveCalls, 0);
  });

  test('linked merge failure is partial and retry merges without registering or upserting', () async {
    final rows = [row(1)];
    final fake = FakeImportRepository()..failMerge = true;
    final decisions = const {1: StudentRegistrationDecision.linkExisting};
    final first = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {1: 'global-1'},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'merge-retry',
      repository: fake,
    );
    expect(first.sensitivePartial, hasLength(1));
    expect(first.sensitivePartial.single.registration?.studentId, 'id-طالب 1');
    expect(first.sensitivePartial.single.registration?.membershipId, 'membership-طالب 1');
    expect(first.sensitivePartial.single.message, contains('تم ربط الطالب'));
    fake.failMerge = false;
    final retried = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {1: 'global-1'},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'merge-retry',
      repository: fake, previousSummary: first, retryRows: {1},
    );
    expect(fake.registerCalls, 1);
    expect(fake.mergeCalls, 2);
    expect(fake.sensitiveCalls, 0);
    expect(retried.linked, hasLength(1));
    expect(retried.accountedRows, 1);
  });

  test('created-new import upserts sensitive data and never merges', () async {
    final rows = [row(1)];
    final fake = FakeImportRepository();
    final summary = await controller.execute(
      rows: rows, decisions: createDecisions(rows), candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'created-upsert',
      repository: fake,
    );
    expect(summary.created, hasLength(1));
    expect(fake.sensitiveCalls, 1);
    expect(fake.mergeCalls, 0);
  });

  test('mixed outcomes, existing, skipped and undecided rows reconcile exactly', () async {
    final rows = [for (var i = 1; i <= 6; i++) row(i)];
    final fake = FakeImportRepository();
    final summary = await controller.execute(
      rows: rows,
      decisions: {
        1: StudentRegistrationDecision.createNew,
        2: StudentRegistrationDecision.linkExisting,
        3: StudentRegistrationDecision.sendForReview,
      },
      candidateIds: const {2: 'global-2'},
      skippedRows: {5}, alreadyInServiceRows: {4}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'run-mixed',
      repository: fake,
    );
    expect(summary.created, hasLength(1));
    expect(summary.linked, hasLength(1));
    expect(summary.sentForReview, hasLength(1));
    expect(summary.alreadyInService, hasLength(1));
    expect(summary.skippedByUser, hasLength(1));
    expect(summary.waitingForDecision, hasLength(1));
    expect(fake.registerCalls, 3);
    expect(summary.isReconciled, isTrue);
    expect(summary.accountedRows, 6);
  });

  test('one mapped RPC failure does not stop the other nine rows', () async {
    final rows = [for (var i = 1; i <= 10; i++) row(i)];
    final fake = FakeImportRepository()..failingNames.add('طالب 3');
    final summary = await controller.execute(
      rows: rows, decisions: createDecisions(rows),
      candidateIds: const {}, skippedRows: {}, alreadyInServiceRows: {},
      lookupFailures: const {}, serviceId: 'service', classId: 'class-1',
      importRunId: 'run-error', repository: fake,
    );
    expect(summary.created, hasLength(9));
    expect(summary.technicalFailures, hasLength(1));
    expect(summary.technicalFailures.single.row.rowNumber, 3);
    expect(summary.technicalFailures.single.message, contains('قد يكون هذا الطالب مسجلًا بالفعل'));
    expect(fake.registerCalls, 10);
    expect(summary.isReconciled, isTrue);
  });

  test('sensitive failure is partial and retry only repeats sensitive upsert', () async {
    final rows = [row(2)];
    final fake = FakeImportRepository()..failSensitive = true;
    final decisions = createDecisions(rows);
    final first = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'run-partial',
      repository: fake,
    );
    expect(first.sensitivePartial, hasLength(1));
    expect(first.technicalFailures, isEmpty);
    fake.failSensitive = false;
    final retried = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'run-partial',
      repository: fake, previousSummary: first, retryRows: {2},
    );
    expect(retried.created, hasLength(1));
    expect(fake.registerCalls, 1);
    expect(fake.sensitiveCalls, 2);
    expect(retried.isReconciled, isTrue);
  });

  test('pending membership is pending approval, never active created or linked', () async {
    final rows = [row(2)];
    final fake = FakeImportRepository()..pending = true;
    final summary = await controller.execute(
      rows: rows, decisions: createDecisions(rows), candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'run-pending',
      repository: fake,
    );
    expect(summary.pendingApproval, hasLength(1));
    expect(summary.created, isEmpty);
    expect(summary.linked, isEmpty);
    expect(summary.isReconciled, isTrue);
  });

  test('failed row retry reuses idempotency key; changed decision changes key', () async {
    final rows = [row(3)];
    final fake = FakeImportRepository()..failingNames.add('طالب 3');
    final decisions = createDecisions(rows);
    final first = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'stable-run',
      repository: fake,
    );
    fake.failingNames.clear();
    final second = await controller.execute(
      rows: rows, decisions: decisions, candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'stable-run',
      repository: fake, previousSummary: first, retryRows: {3},
    );
    expect(fake.keys[0], fake.keys[1]);
    final changed = studentImportIdempotencyKey(
      importRunId: 'stable-run', rowNumber: 3, decision: 'link_existing',
      existingStudentId: 'global-3',
    );
    expect(changed, isNot(fake.keys.first));
    expect(second.created, hasLength(1));
  });

  test('undecided match remains waiting and is never sent to the server', () async {
    final rows = [row(4)];
    final fake = FakeImportRepository();
    final summary = await controller.execute(
      rows: rows, decisions: const {}, candidateIds: const {},
      skippedRows: {}, alreadyInServiceRows: {}, lookupFailures: const {},
      serviceId: 'service', classId: 'class-1', importRunId: 'waiting-run',
      repository: fake,
    );
    expect(summary.waitingForDecision.single.row.rowNumber, 4);
    expect(fake.registerCalls, 0);
    expect(summary.isReconciled, isTrue);
  });

  test('every audited SQL error maps to a non-empty Arabic message', () {
    const errors = <String>[
      'possible_duplicate',
      'student_already_in_service',
      'candidate_no_longer_matches',
      'service_access_required',
      'class_does_not_belong_to_service',
      'verified_link_requires_overall_or_target_class_access',
      'idempotency_key_reused_with_different_payload',
      'required_student_fields_missing',
    ];
    for (final error in errors) {
      final mapped = StudentImportRegistrationException.mapMessage(error);
      expect(StudentImportRegistrationException(mapped).arabicMessage, isNotEmpty, reason: error);
      expect(mapped, isNot(StudentImportErrorCode.unknown), reason: error);
    }
  });
}
