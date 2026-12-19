import '../domain/entities/student_candidate.dart';
import '../domain/entities/linked_student_sensitive_merge_result.dart';
import '../domain/entities/student_import_registration.dart';
import 'excel_student_import_service.dart';

typedef ImportRegisterV3 = Future<StudentImportRegistrationResult> Function({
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
  required bool isDeacon,
  required String status,
  String? proposedClassId,
  String? notes,
  String? importRunId,
});

typedef ImportSensitiveUpsert = Future<void> Function(
  String studentId,
  Map<String, dynamic> data,
);

typedef ImportSensitiveMerge = Future<LinkedStudentSensitiveMergeResult> Function(
  String serviceId,
  String membershipId,
  Map<String, dynamic> data,
);

abstract interface class ImportExecutionRepository {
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
    required bool isDeacon,
    required String status,
    String? proposedClassId,
    String? notes,
    String? importRunId,
  });

  Future<void> upsertStudentSensitiveData(
    String studentId,
    Map<String, dynamic> data,
  );

  Future<LinkedStudentSensitiveMergeResult> mergeLinkedStudentSensitiveData(
    String serviceId,
    String membershipId,
    Map<String, dynamic> data,
  );
}

class CallbackImportExecutionRepository implements ImportExecutionRepository {
  const CallbackImportExecutionRepository({
    required this.register,
    required this.upsertSensitive,
    required this.mergeSensitive,
  });
  final ImportRegisterV3 register;
  final ImportSensitiveUpsert upsertSensitive;
  final ImportSensitiveMerge mergeSensitive;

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
  }) => register(
    serviceId: serviceId, decision: decision, name: name,
    birthDate: birthDate, grade: grade, enrollmentDate: enrollmentDate,
    idempotencyKey: idempotencyKey, classId: classId,
    existingStudentId: existingStudentId, phone: phone, photoPath: photoPath,
    school: school, isDeacon: isDeacon, status: status,
    proposedClassId: proposedClassId, notes: notes, importRunId: importRunId,
  );

  @override
  Future<void> upsertStudentSensitiveData(String studentId, Map<String, dynamic> data) =>
      upsertSensitive(studentId, data);

  @override
  Future<LinkedStudentSensitiveMergeResult> mergeLinkedStudentSensitiveData(
    String serviceId,
    String membershipId,
    Map<String, dynamic> data,
  ) => mergeSensitive(serviceId, membershipId, data);
}

enum ImportFinalStatus {
  created,
  linked,
  sentForReview,
  alreadyInService,
  pendingApproval,
  validationError,
  skippedByUser,
  waitingForDecision,
  lookupFailed,
  technicalFailure,
  sensitivePartial,
}

class ImportRowResult {
  const ImportRowResult({
    required this.row,
    required this.status,
    required this.message,
    this.registration,
  });
  final ParsedStudentRow row;
  final ImportFinalStatus status;
  final String message;
  final StudentImportRegistrationResult? registration;
}

class ImportRunSummary {
  ImportRunSummary({required this.totalRows, required List<ImportRowResult> results})
      : results = List.unmodifiable(results) {
    assert(isReconciled, 'Import result groups must reconcile to totalRows.');
  }

  final int totalRows;
  final List<ImportRowResult> results;

  List<ImportRowResult> _group(ImportFinalStatus status) =>
      results.where((item) => item.status == status).toList(growable: false);

  List<ImportRowResult> get created => _group(ImportFinalStatus.created);
  List<ImportRowResult> get linked => _group(ImportFinalStatus.linked);
  List<ImportRowResult> get sentForReview => _group(ImportFinalStatus.sentForReview);
  List<ImportRowResult> get alreadyInService => _group(ImportFinalStatus.alreadyInService);
  List<ImportRowResult> get pendingApproval => _group(ImportFinalStatus.pendingApproval);
  List<ImportRowResult> get validationErrors => _group(ImportFinalStatus.validationError);
  List<ImportRowResult> get skippedByUser => _group(ImportFinalStatus.skippedByUser);
  List<ImportRowResult> get waitingForDecision => _group(ImportFinalStatus.waitingForDecision);
  List<ImportRowResult> get lookupFailed => _group(ImportFinalStatus.lookupFailed);
  List<ImportRowResult> get technicalFailures => _group(ImportFinalStatus.technicalFailure);
  List<ImportRowResult> get sensitivePartial => _group(ImportFinalStatus.sensitivePartial);

  int get accountedRows => created.length + linked.length + sentForReview.length +
      alreadyInService.length + pendingApproval.length + validationErrors.length +
      skippedByUser.length + waitingForDecision.length + lookupFailed.length +
      technicalFailures.length + sensitivePartial.length;
  bool get isReconciled => accountedRows == totalRows;
}

class ImportExecutionController {
  const ImportExecutionController();

  Map<String, dynamic> _nonEmptySensitiveValues(Map<String, dynamic> values) =>
      Map<String, dynamic>.fromEntries(values.entries.where((entry) =>
          entry.value != null && entry.value.toString().trim().isNotEmpty));

  Future<ImportRunSummary> execute({
    required List<ParsedStudentRow> rows,
    required Map<int, StudentRegistrationDecision> decisions,
    required Map<int, String> candidateIds,
    required Set<int> skippedRows,
    required Set<int> alreadyInServiceRows,
    Map<int, String> alreadyInServiceNames = const {},
    required Map<int, String> lookupFailures,
    required String serviceId,
    required String classId,
    required String importRunId,
    required ImportExecutionRepository repository,
    ImportRunSummary? previousSummary,
    Set<int> retryRows = const {},
  }) async {
    final previous = {
      for (final item in previousSummary?.results ?? const <ImportRowResult>[])
        item.row.rowNumber: item,
    };
    final results = <ImportRowResult>[];
    for (final row in rows) {
      final number = row.rowNumber;
      final old = previous[number];
      if (retryRows.contains(number) && old?.status == ImportFinalStatus.sensitivePartial) {
        final registration = old!.registration;
        try {
          if (registration == null || registration.studentId == null) {
            throw StateError('Student registration identifiers are missing.');
          }
          if (registration.outcome == StudentImportOutcome.linkedExisting) {
            if (registration.membershipId == null) {
              throw StateError('Linked membership identifier is missing.');
            }
            final merged = await repository.mergeLinkedStudentSensitiveData(
              serviceId,
              registration.membershipId!,
              _nonEmptySensitiveValues(row.sensitiveData),
            );
            results.add(ImportRowResult(
              row: row,
              status: ImportFinalStatus.linked,
              message: merged.filledColumns.isNotEmpty
                  ? 'تم دمج بيانات الطالب: ${merged.filledColumns.length} حقول'
                  : 'بيانات الطالب موجودة بالفعل',
              registration: registration,
            ));
          } else if (registration.outcome == StudentImportOutcome.createdNew) {
            await repository.upsertStudentSensitiveData(
              registration.studentId!,
              _nonEmptySensitiveValues(row.sensitiveData),
            );
            results.add(ImportRowResult(
              row: row,
              status: registration.membershipStatus == StudentImportMembershipStatus.pending
                  ? ImportFinalStatus.pendingApproval
                  : ImportFinalStatus.created,
              message: 'تم حفظ البيانات الحساسة بنجاح.',
              registration: registration,
            ));
          } else {
            throw StateError('Unsupported partial import outcome.');
          }
        } catch (_) {
          results.add(ImportRowResult(
            row: row,
            status: ImportFinalStatus.sensitivePartial,
            message: registration?.outcome == StudentImportOutcome.linkedExisting
                ? 'تم ربط الطالب لكن تعذر دمج البيانات السرية. يمكنك إعادة المحاولة.'
                : 'تم تسجيل الطالب لكن تعذر حفظ البيانات الحساسة. أعد محاولة الحفظ.',
            registration: registration,
          ));
        }
        continue;
      }
      if (old != null && !retryRows.contains(number) &&
          !(old.status == ImportFinalStatus.waitingForDecision && decisions.containsKey(number))) {
        results.add(old);
        continue;
      }
      if (!row.isValid) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.validationError,
          message: row.errors.isNotEmpty ? row.errors.join(' • ') : row.duplicateReason ?? 'بيانات الصف غير صالحة.'));
        continue;
      }
      if (alreadyInServiceRows.contains(number)) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.alreadyInService,
          message: alreadyInServiceNames[number] == null
              ? 'الطالب مسجل بالفعل في هذه الخدمة.'
              : 'الطالب مسجل بالفعل في هذه الخدمة باسم: ${alreadyInServiceNames[number]}'));
        continue;
      }
      if (lookupFailures.containsKey(number)) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.lookupFailed,
          message: 'تعذر البحث عن المطابقات: ${lookupFailures[number]}'));
        continue;
      }
      if (skippedRows.contains(number)) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.skippedByUser,
          message: 'تم تخطي الصف بقرار المستخدم.'));
        continue;
      }
      final decision = decisions[number];
      if (decision == null) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.waitingForDecision,
          message: 'في انتظار قرار مسؤول الخدمة.'));
        continue;
      }
      if (row.birthDate == null || (row.grade ?? '').trim().isEmpty) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.validationError,
          message: 'تاريخ الميلاد والمرحلة الدراسية مطلوبان.'));
        continue;
      }
      final key = studentImportIdempotencyKey(
        importRunId: importRunId, rowNumber: number,
        decision: decision.wireValue, existingStudentId: candidateIds[number],
      );
      try {
        final registration = await repository.registerServiceStudentV3(
          serviceId: serviceId, decision: decision,
          existingStudentId: candidateIds[number], name: row.name,
          birthDate: row.birthDate!, phone: row.phone, school: row.school,
          grade: row.grade!, isDeacon: row.isDeacon, photoPath: row.photoPath,
          enrollmentDate: row.enrollmentDate ?? DateTime.now(),
          status: 'active', classId: classId, proposedClassId: null,
          notes: row.generalNotes, idempotencyKey: key, importRunId: importRunId,
        );
        if (registration.outcome == StudentImportOutcome.linkedExisting) {
          try {
            if (registration.studentId == null || registration.membershipId == null) throw StateError('Linked registration identifiers are missing.');
            final merged = await repository.mergeLinkedStudentSensitiveData(serviceId, registration.membershipId!, _nonEmptySensitiveValues(row.sensitiveData));
            results.add(ImportRowResult(row: row, status: ImportFinalStatus.linked,
              message: merged.filledColumns.isNotEmpty ? 'تم دمج بيانات الطالب: ${merged.filledColumns.length} حقول' : 'بيانات الطالب موجودة بالفعل',
              registration: registration));
          } catch (_) {
            results.add(ImportRowResult(row: row, status: ImportFinalStatus.sensitivePartial,
              message: 'تم ربط الطالب لكن تعذر دمج البيانات السرية. يمكنك إعادة المحاولة.', registration: registration));
          }
          continue;
        }
        if (registration.outcome == StudentImportOutcome.createdNew &&
            registration.studentId != null &&
            row.sensitiveData.values.any((v) => v != null && v.toString().trim().isNotEmpty)) {
          try {
            await repository.upsertStudentSensitiveData(registration.studentId!, row.sensitiveData);
          } catch (_) {
            results.add(ImportRowResult(row: row, status: ImportFinalStatus.sensitivePartial,
              message: 'تم تسجيل الطالب لكن تعذر حفظ البيانات الحساسة. أعد محاولة الحفظ.',
              registration: registration));
            continue;
          }
        }
        if (registration.outcome != StudentImportOutcome.sentForReview &&
            registration.membershipStatus == StudentImportMembershipStatus.pending) {
          results.add(ImportRowResult(row: row, status: ImportFinalStatus.pendingApproval,
            message: 'تم التسجيل، لكن العضوية بانتظار الاعتماد وليست نشطة في الفصل.',
            registration: registration));
          continue;
        }
        final status = switch (registration.outcome) {
          StudentImportOutcome.createdNew => ImportFinalStatus.created,
          StudentImportOutcome.linkedExisting => ImportFinalStatus.linked,
          StudentImportOutcome.sentForReview => ImportFinalStatus.sentForReview,
          StudentImportOutcome.unknown => ImportFinalStatus.technicalFailure,
        };
        results.add(ImportRowResult(row: row, status: status,
          message: switch (status) {
            ImportFinalStatus.created => 'تم إنشاء الطالب وتسجيله في الفصل.',
            ImportFinalStatus.linked => 'تم ربط الطالب الموجود بالخدمة والفصل.',
            ImportFinalStatus.sentForReview => 'تم إرسال طلب التسجيل للمراجعة.',
            _ => 'استلم النظام نتيجة غير معروفة.',
          }, registration: registration));
      } on StudentImportRegistrationException catch (error) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.technicalFailure,
          message: error.arabicMessage));
      } catch (_) {
        results.add(ImportRowResult(row: row, status: ImportFinalStatus.technicalFailure,
          message: 'حدث خطأ تقني أثناء تسجيل الصف. يمكنك إعادة المحاولة.'));
      }
    }
    return ImportRunSummary(totalRows: rows.length, results: results);
  }
}
