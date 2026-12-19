import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_candidate.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_import_registration.dart';
import 'package:church_service_management_system/features/students/services/excel_student_import_service.dart';

void main() {
  group('StudentImportRegistrationException mapping', () {
    final cases = <String, StudentImportErrorCode>{
      'class_not_in_service': StudentImportErrorCode.classNotInService,
      'student_already_in_service': StudentImportErrorCode.studentAlreadyInService,
      'candidate_no_longer_matches': StudentImportErrorCode.candidateNoLongerMatches,
      'verified_link_requires_overall_or_target_class_access': StudentImportErrorCode.verifiedLinkRequiresAccess,
      'service_access_required': StudentImportErrorCode.serviceAccessRequired,
      'possible_duplicate': StudentImportErrorCode.possibleDuplicate,
      'idempotency_key_reused_with_different_payload': StudentImportErrorCode.idempotencyKeyReused,
      'required_student_fields_missing': StudentImportErrorCode.requiredFieldsMissing,
    };
    for (final entry in cases.entries) {
      test('maps ${entry.key}', () {
        expect(StudentImportRegistrationException.mapMessage(entry.key), entry.value);
        expect(StudentImportRegistrationException(entry.value).arabicMessage, isNotEmpty);
      });
    }
    test('unknown server message maps safely', () {
      expect(StudentImportRegistrationException.mapMessage('other'), StudentImportErrorCode.unknown);
    });
  });

  group('v2 import candidate classification', () {
    test('weak and absent candidates are ready; strong/probable need decisions; lookup failure is isolated', () async {
      final rows = List.generate(5, (i) => ParsedStudentRow(
        rowNumber: i + 2, name: 'طالب اختبار $i',
        birthDate: DateTime(2014, 1, i + 1), grade: 'الخامس',
      ));
      final result = await const ExcelStudentImportService().classifyCandidateMatchesV2(
        validRows: rows,
        serviceId: 'service',
        maxConcurrent: 5,
        findCandidates: ({required serviceId, required name, birthDate, phone}) async {
          if (name.endsWith('0')) return const [];
          if (name.endsWith('1')) {
            return const [StudentCandidate(
              studentId: 'weak', displayName: 'مرشح ضعيف', matchStrength: 'weak')];
          }
          if (name.endsWith('2')) {
            return const [StudentCandidate(
              studentId: 'strong', displayName: 'مرشح قوي', matchStrength: 'strong')];
          }
          if (name.endsWith('3')) {
            return const [StudentCandidate(
              studentId: 'probable', displayName: 'مرشح محتمل', matchStrength: 'probable')];
          }
          throw StateError('lookup unavailable');
        },
      );
      expect(result.readyToCreate.map((r) => r.rowNumber), containsAll([2, 3]));
      expect(result.needsDecision.map((r) => r.row.rowNumber), containsAll([4, 5]));
      expect(result.lookupFailures.keys.toList(), [6]);
    });

    test('already-in-service candidate is separated and never treated as a link decision', () async {
      final row = ParsedStudentRow(rowNumber: 2, name: 'طالب موجود');
      final result = await const ExcelStudentImportService().classifyCandidateMatchesV2(
        validRows: [row], serviceId: 'service',
        findCandidates: ({required serviceId, required name, birthDate, phone}) async => const [
          StudentCandidate(studentId: 'same', displayName: 'طالب موجود', alreadyInService: true, matchStrength: 'strong'),
        ],
      );
      expect(result.alreadyInService.single.row, same(row));
      expect(result.needsDecision, isEmpty);
      expect(result.readyToCreate, isEmpty);
    });

    test('duplicate candidates remain manual decisions and no candidate is auto-linked', () async {
      final row = ParsedStudentRow(rowNumber: 2, name: 'اسم متكرر');
      final result = await const ExcelStudentImportService().classifyCandidateMatchesV2(
        validRows: [row], serviceId: 'service',
        findCandidates: ({required serviceId, required name, birthDate, phone}) async => const [
          StudentCandidate(studentId: 'a', displayName: 'أ', matchStrength: 'strong'),
          StudentCandidate(studentId: 'b', displayName: 'ب', matchStrength: 'probable'),
        ],
      );
      expect(result.needsDecision.single.candidates, hasLength(2));
      expect(result.readyToCreate, isEmpty);
    });
  });

  test('import idempotency key is stable for retries and changes with the decision or candidate', () {
    final first = studentImportIdempotencyKey(
      importRunId: 'run-1', rowNumber: 7, decision: 'link_existing',
      existingStudentId: 'student-a',
    );
    final retry = studentImportIdempotencyKey(
      importRunId: 'run-1', rowNumber: 7, decision: 'link_existing',
      existingStudentId: 'student-a',
    );
    final changedDecision = studentImportIdempotencyKey(
      importRunId: 'run-1', rowNumber: 7, decision: 'create_new',
    );
    expect(retry, first);
    expect(changedDecision, isNot(first));
  });

  test('13 rows with no usable candidates are all ready to create', () async {
    final rows = List.generate(13, (i) => ParsedStudentRow(
      rowNumber: i + 2, name: 'طالب جديد $i',
      birthDate: DateTime(2014, 1, 1), grade: 'الخامس',
    ));
    final result = await const ExcelStudentImportService().classifyCandidateMatchesV2(
      validRows: rows, serviceId: 'service',
      findCandidates: ({required serviceId, required name, birthDate, phone}) async => const [],
    );
    expect(result.readyToCreate, hasLength(13));
    expect(result.needsDecision, isEmpty);
    expect(result.alreadyInService, isEmpty);
    expect(result.lookupFailures, isEmpty);
  });

  test('13 cross-service strong matches all require explicit leader decisions', () async {
    final rows = List.generate(13, (i) => ParsedStudentRow(
      rowNumber: i + 2, name: 'طالب موجود $i',
      birthDate: DateTime(2014, 1, 1), grade: 'الخامس',
    ));
    final result = await const ExcelStudentImportService().classifyCandidateMatchesV2(
      validRows: rows, serviceId: 'service',
      findCandidates: ({required serviceId, required name, birthDate, phone}) async => [
        StudentCandidate(
          studentId: 'global-$name', displayName: name,
          matchStrength: 'strong', existsInOtherService: true,
        ),
      ],
    );
    expect(result.needsDecision, hasLength(13));
    expect(result.readyToCreate, isEmpty);
    expect(result.alreadyInService, isEmpty);
    expect(result.needsDecision.every((row) => row.candidates.single.existsInOtherService), isTrue);
  });

  test('v3 result decodes outcome and pending membership distinctly', () {
    final result = StudentImportRegistrationResult.fromMap({
      'outcome': 'linked_existing', 'membership_status': 'pending',
      'student_id': 'student-id', 'membership_id': 'membership-id',
      'effective_class_id': null, 'review_request_id': null,
    });
    expect(result.outcome, StudentImportOutcome.linkedExisting);
    expect(result.membershipStatus, StudentImportMembershipStatus.pending);
    expect(result.studentId, 'student-id');
    expect(result.membershipId, 'membership-id');
  });
}
