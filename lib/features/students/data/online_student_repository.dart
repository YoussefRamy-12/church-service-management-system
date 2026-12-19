import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/entities/sensitive_student_data.dart';
import '../domain/entities/linked_student_sensitive_merge_result.dart';
import '../domain/entities/student.dart';
import '../domain/entities/student_candidate.dart';
import '../domain/entities/student_import_registration.dart';
import '../domain/repositories/student_repository.dart';

/// Online-only repository for student data operations directly against Supabase.
///
/// Bypasses local Drift/SQLite caching and mutation queues.
class OnlineStudentRepository implements StudentRepository {
  const OnlineStudentRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<Student>> watchStudentsForClass(String classId) async* {
    final service = await _client.from('classes')
        .select('service_id').eq('id', classId).maybeSingle();
    if (service == null) {
      yield [];
      return;
    }
    final rows = await _client.rpc(
      'get_service_student_directory',
      params: {'p_service_id': service['service_id']},
    );
    yield (rows as List)
        .map((row) => _fromMembershipRow(Map<String, dynamic>.from(row as Map)))
        .where((student) =>
            (student.membershipStatus == 'active' || student.membershipStatus == 'pending') &&
            (student.currentClassId == classId || student.proposedClassId == classId))
        .toList();
  }

  @override
  Stream<List<Student>> watchStudentsForService(String serviceId) async* {
    final rows = await _client.rpc(
      'get_service_student_directory',
      params: {'p_service_id': serviceId},
    );
    yield (rows as List)
        .map((row) => _fromMembershipRow(Map<String, dynamic>.from(row as Map)))
        .where((student) => student.membershipStatus == 'active' || student.membershipStatus == 'pending')
        .toList();
  }

  @override
  Future<void> refreshStudents(String classId) async {
    await watchStudentsForClass(classId).first;
  }

  @override
  Future<void> refreshStudentsForService(String serviceId) async {
    await watchStudentsForService(serviceId).first;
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
    final id = membershipId;
    if (id == null) throw StateError('Student membership is required for editing.');
    final current = await _fetchMembership(id);
    final ownsIdentity = current.serviceId == current.identityServiceId;
    if (!ownsIdentity && _hasSensitiveData(sensitiveData)) {
      throw StateError(
        'Confidential student data can only be changed by the identity-owning service.',
      );
    }
    await _client.rpc('update_service_student', params: {
      'p_membership_id': id,
      'p_name': name.trim(),
      'p_birth_date': birthDate?.toIso8601String().split('T').first,
      'p_phone': phone,
      'p_photo_path': photoPath,
      'p_school': school,
      'p_grade': grade,
      'p_is_deacon': isDeacon,
      'p_enrollment_date': enrollmentAt?.toIso8601String(),
      'p_notes': notes,
    });
    if (sensitiveData != null && ownsIdentity) {
      final map = sensitiveData.toMap();
      if (map.values.any((v) => v != null && v.toString().trim().isNotEmpty)) {
        await _safeUpsertSensitiveData(studentId, map);
      }
    }
    return _fetchMembership(id);
  }

  @override
  Future<Student> approvePending(String studentId, {String? membershipId}) async {
    final id = membershipId;
    if (id == null) throw StateError('Student membership is required for approval.');
    await _client.rpc('approve_service_student', params: {'p_membership_id': id});
    return _fetchMembership(id);
  }

  @override
  Future<void> deleteStudent(String studentId, {String? membershipId}) async {
    final id = membershipId;
    if (id == null) throw StateError('Student membership is required for archival.');
    await _client.rpc('archive_service_student', params: {'p_membership_id': id});
  }

  @override
  Future<Student> assignClass(
    String studentId,
    String classId, {
    String? membershipId,
  }) async {
    final id = membershipId;
    if (id == null) throw StateError('Student membership is required for class assignment.');
    await _client.rpc('assign_service_student_class', params: {
      'p_membership_id': id,
      'p_class_id': classId,
    });
    return _fetchMembership(id);
  }

  Future<Student> _fetchMembership(String membershipId) async {
    final membership = await _client.from('service_students')
        .select('service_id').eq('id', membershipId).single();
    final rows = await _client.rpc(
      'get_service_student_directory',
      params: {'p_service_id': membership['service_id']},
    );
    final match = (rows as List)
        .map((row) => _fromMembershipRow(Map<String, dynamic>.from(row as Map)))
        .where((student) => student.membershipId == membershipId);
    return match.first;
  }


  @override
  Future<SensitiveStudentData?> getSensitiveData(
    String studentId, {
    String? serviceId,
    String? identityServiceId,
  }) async {
    final row = await _client
        .from('student_sensitive_data')
        .select()
        .eq('student_id', studentId)
        .maybeSingle();
    if (row == null) return null;
    return SensitiveStudentData.fromMap(row, studentId: studentId);
  }

  Future<LinkedStudentSensitiveMergeResult> mergeLinkedStudentSensitiveData(
    String serviceId,
    String membershipId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _client.rpc(
        'merge_linked_student_sensitive_data',
        params: {
          'p_service_id': serviceId,
          'p_membership_id': membershipId,
          'p_data': data,
        },
      );
      if (response is! Map) {
        throw const FormatException('Unexpected sensitive merge response.');
      }
      final result = Map<String, dynamic>.from(response);
      return LinkedStudentSensitiveMergeResult(
        created: result['created'] == true,
        filledColumns: (result['filled_columns'] as List? ?? const [])
            .map((value) => value.toString()).toList(growable: false),
        skippedColumns: (result['skipped_columns'] as List? ?? const [])
            .map((value) => value.toString()).toList(growable: false),
      );
    } on PostgrestException catch (error, stackTrace) {
      final message = error.message.toLowerCase();
      final isAccessError = error.code == '42501' ||
          message.contains('permission denied') ||
          message.contains('not authorized') ||
          message.contains('insufficient privilege') ||
          message.contains('service_access_required');
      if (isAccessError) {
        throw LinkedStudentSensitiveMergeException(
          'لا تملك صلاحية دمج البيانات الحساسة لهذا الطالب.',
          cause: error,
          stackTrace: stackTrace,
        );
      }
      rethrow;
    }
  }

  bool _hasSensitiveData(SensitiveStudentData? data) =>
      data != null &&
      data.toMap().values.any(
        (value) => value != null && value.toString().trim().isNotEmpty,
      );

  Student _fromMembershipRow(Map<String, dynamic> row) {
    final status = row['membership_status'] as String;
    return Student(
      id: row['student_id'] as String,
      membershipId: row['membership_id'] as String,
      membershipStatus: status,
      serviceId: row['service_id'] as String,
      identityServiceId: row['identity_service_id'] as String?,
      name: row['student_name'] as String? ?? '',
      approvalStatus: status == 'pending' ? 'pending' : 'approved',
      currentClassId: row['class_id'] as String?,
      proposedClassId: row['proposed_class_id'] as String?,
      birthDate: _date(row['birth_date']),
      phone: row['phone'] as String?,
      school: row['school'] as String?,
      grade: row['grade'] as String?,
      isDeacon: row['is_deacon'] as bool? ?? false,
      enrollmentAt: _date(row['enrollment_date']),
      photoPath: row['photo_path'] as String?,
      notes: row['membership_notes'] as String?,
    );
  }

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString());

  Future<void> _safeUpsertSensitiveData(
    String studentId,
    Map<String, dynamic> data,
  ) async {
    final payload = <String, dynamic>{
      'student_id': studentId,
      ...data,
    };

    while (payload.length > 1) {
      try {
        await _client.from('student_sensitive_data').upsert(
              payload,
              onConflict: 'student_id',
            );
        return;
      } on PostgrestException catch (e) {
        if (e.code == 'PGRST204' ||
            e.message.contains('Could not find the column')) {
          final match = RegExp(r"column '([^']+)'").firstMatch(e.message);
          if (match != null) {
            final missingCol = match.group(1);
            if (missingCol != null && payload.containsKey(missingCol)) {
              payload.remove(missingCol);
              continue;
            }
          }
        }
        rethrow;
      }
    }
  }

  /// Upserts sensitive student data for a newly created student.
  Future<void> upsertSensitiveData(
    String studentId,
    Map<String, dynamic> data,
  ) =>
      _safeUpsertSensitiveData(studentId, data);

  /// Calls `find_student_candidates` RPC to locate potential duplicate students.
  Future<List<StudentCandidate>> findStudentCandidates({
    required String serviceId,
    required String name,
    DateTime? birthDate,
    String? phone,
  }) async {
    final rows = await _client.rpc(
      'find_student_candidates',
      params: {
        'p_service_id': serviceId,
        'p_name': name,
        'p_birth_date': birthDate?.toIso8601String().split('T').first,
        'p_phone': phone,
      },
    );
    if (rows is! List) return const [];
    return rows
        .map((row) => StudentCandidate.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false);
  }

  /// Searches the privacy-safe v2 candidate RPC. Existing v1 lookup remains unchanged.
  Future<List<StudentCandidate>> findStudentCandidatesV2({
    required String serviceId,
    required String name,
    DateTime? birthDate,
    String? phone,
  }) async {
    final rows = await _client.rpc('find_student_candidates_v2', params: {
      'p_service_id': serviceId,
      'p_name': name,
      'p_birth_date': birthDate?.toIso8601String().split('T').first,
      'p_phone': phone,
    });
    if (rows is! List) return const [];
    return rows.map((row) => StudentCandidate.fromMap(
      Map<String, dynamic>.from(row as Map),
    )).toList(growable: false);
  }

  /// Executes the import-specific v3 decision RPC without changing v2 callers.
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
    try {
      final response = await _client.rpc('register_service_student_v3', params: {
        'p_service_id': serviceId,
        'p_decision': decision.wireValue,
        'p_existing_student_id': existingStudentId,
        'p_name': name,
        'p_birth_date': birthDate.toIso8601String().split('T').first,
        'p_phone': phone,
        'p_photo_path': photoPath,
        'p_school': school,
        'p_grade': grade,
        'p_is_deacon': isDeacon,
        'p_enrollment_date': enrollmentDate.toIso8601String().split('T').first,
        'p_status': status,
        'p_idempotency_key': idempotencyKey,
        'p_class_id': classId,
        'p_proposed_class_id': proposedClassId,
        'p_notes': notes,
        'p_import_run_id': importRunId,
      });
      return StudentImportRegistrationResult.fromMap(
        Map<String, dynamic>.from(response as Map),
      );
    } on PostgrestException catch (error) {
      throw StudentImportRegistrationException(
        StudentImportRegistrationException.mapMessage(error.message),
        rawMessage: error.message,
      );
    }
  }

  /// Calls `register_service_student_v2` RPC with explicit identity decision
  /// and a client-generated idempotency key.
  Future<StudentRegistrationV2Result> registerServiceStudentV2({
    required String serviceId,
    required String name,
    DateTime? birthDate,
    String? phone,
    String? photoPath,
    String? school,
    String? grade,
    bool isDeacon = false,
    DateTime? enrollmentDate,
    String? notes,
    String? currentClassId,
    String? proposedClassId,
    String status = 'pending',
    required StudentRegistrationDecision decision,
    String? existingStudentId,
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? const Uuid().v4();
    final response = await _client.rpc(
      'register_service_student_v2',
      params: {
        'p_service_id': serviceId,
        'p_name': name,
        'p_birth_date': birthDate?.toIso8601String().split('T').first,
        'p_phone': phone,
        'p_photo_path': photoPath,
        'p_school': school,
        'p_grade': grade,
        'p_is_deacon': isDeacon,
        'p_enrollment_date': enrollmentDate?.toIso8601String(),
        'p_notes': notes,
        'p_class_id': currentClassId,
        'p_proposed_class_id': proposedClassId,
        'p_status': status,
        'p_decision': decision.wireValue,
        'p_existing_student_id': existingStudentId,
        'p_idempotency_key': key,
      },
    );
    return StudentRegistrationV2Result.fromMap(
      Map<String, dynamic>.from(response as Map),
    );
  }
}
