import 'package:uuid/uuid.dart';
import 'package:uuid/enums.dart';

enum StudentImportOutcome { createdNew, linkedExisting, sentForReview, unknown }
enum StudentImportMembershipStatus { active, pending, unknown }
enum StudentImportErrorCode {
  classNotInService, studentAlreadyInService, candidateNoLongerMatches,
  verifiedLinkRequiresAccess, serviceAccessRequired, possibleDuplicate,
  idempotencyKeyReused, requiredFieldsMissing, unknown,
}
extension StudentImportErrorCodeMessage on StudentImportErrorCode {
  String get arabicMessage => switch (this) {
    StudentImportErrorCode.classNotInService => 'الفصل المحدد لا يتبع هذه الخدمة.',
    StudentImportErrorCode.studentAlreadyInService => 'هذا الطالب مسجل بالفعل في الخدمة.',
    StudentImportErrorCode.candidateNoLongerMatches => 'لم تعد بيانات الطالب متطابقة بما يكفي. أعد البحث قبل الربط.',
    StudentImportErrorCode.verifiedLinkRequiresAccess => 'لا تملك صلاحية ربط هذا الطالب بالفصل المحدد.',
    StudentImportErrorCode.serviceAccessRequired => 'لا تملك صلاحية التسجيل في هذه الخدمة.',
    StudentImportErrorCode.possibleDuplicate => 'قد يكون هذا الطالب مسجلًا بالفعل. راجع بياناته قبل المحاولة مرة أخرى.',
    StudentImportErrorCode.idempotencyKeyReused => 'تم استخدام مفتاح العملية لبيانات مختلفة. أعد المحاولة بقرار جديد.',
    StudentImportErrorCode.requiredFieldsMissing => 'توجد بيانات إلزامية ناقصة: الاسم أو تاريخ الميلاد أو المرحلة أو تاريخ الالتحاق.',
    StudentImportErrorCode.unknown => 'حدث خطأ تقني أثناء تسجيل الطالب. يمكنك إعادة المحاولة.',
  };
}
class StudentImportRegistrationException implements Exception {
  const StudentImportRegistrationException(this.code, {this.rawMessage});
  final StudentImportErrorCode code;
  final String? rawMessage;
  String get arabicMessage => code.arabicMessage;
  static StudentImportErrorCode mapMessage(String message) {
    if (message.contains('class_not_in_service') || message.contains('class_does_not_belong_to_service')) return StudentImportErrorCode.classNotInService;
    if (message.contains('student_already_in_service')) return StudentImportErrorCode.studentAlreadyInService;
    if (message.contains('candidate_no_longer_matches')) return StudentImportErrorCode.candidateNoLongerMatches;
    if (message.contains('verified_link_requires_overall_or_target_class_access')) return StudentImportErrorCode.verifiedLinkRequiresAccess;
    if (message.contains('service_access_required')) return StudentImportErrorCode.serviceAccessRequired;
    if (message.contains('possible_duplicate')) return StudentImportErrorCode.possibleDuplicate;
    if (message.contains('idempotency_key_reused_with_different_payload')) return StudentImportErrorCode.idempotencyKeyReused;
    if (message.contains('required_student_fields_missing')) return StudentImportErrorCode.requiredFieldsMissing;
    return StudentImportErrorCode.unknown;
  }
  @override String toString() => arabicMessage;
}
class StudentImportRegistrationResult {
  const StudentImportRegistrationResult({
    required this.outcome, required this.membershipStatus,
    this.studentId, this.membershipId, this.effectiveClassId, this.reviewRequestId,
  });
  final StudentImportOutcome outcome;
  final StudentImportMembershipStatus membershipStatus;
  final String? studentId, membershipId, effectiveClassId, reviewRequestId;
  factory StudentImportRegistrationResult.fromMap(Map<String, dynamic> map) {
    final outcome = switch ((map['outcome'] ?? '').toString()) {
      'created_new' => StudentImportOutcome.createdNew,
      'linked_existing' => StudentImportOutcome.linkedExisting,
      'sent_for_review' => StudentImportOutcome.sentForReview,
      _ => StudentImportOutcome.unknown,
    };
    final status = switch ((map['membership_status'] ?? '').toString()) {
      'active' => StudentImportMembershipStatus.active,
      'pending' => StudentImportMembershipStatus.pending,
      _ => StudentImportMembershipStatus.unknown,
    };
    return StudentImportRegistrationResult(
      outcome: outcome, membershipStatus: status,
      studentId: map['student_id']?.toString(),
      membershipId: map['membership_id']?.toString(),
      effectiveClassId: map['effective_class_id']?.toString(),
      reviewRequestId: map['review_request_id']?.toString(),
    );
  }
}

String studentImportIdempotencyKey({
  required String importRunId,
  required int rowNumber,
  required String decision,
  String? existingStudentId,
}) => const Uuid().v5(
  Namespace.url,
  '$importRunId:$rowNumber:$decision:${existingStudentId ?? ''}',
);
