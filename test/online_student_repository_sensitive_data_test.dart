import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/features/students/data/online_student_repository.dart';
import 'package:church_service_management_system/features/students/domain/entities/linked_student_sensitive_merge_result.dart';

void main() {
  test('getSensitiveData queries RLS for a non-identity-owning service', () async {
    var requestedUrl = '';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response(
          jsonEncode({
            'student_id': 'student-1',
            'father_job': 'مهندس',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);

    final repository = OnlineStudentRepository(client);
    final result = await repository.getSensitiveData(
      'student-1',
      serviceId: 'service-2',
      identityServiceId: 'service-1',
    );

    expect(result?.fatherJob, 'مهندس');
    expect(requestedUrl, contains('student_sensitive_data'));
    expect(requestedUrl, contains('student_id=eq.student-1'));
  });

  test('merge RPC parses a typed result and sends the expected parameters', () async {
    String? requestBody;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requestBody = request.body;
        return http.Response(
          jsonEncode({
            'created': false,
            'filled_columns': ['father_job'],
            'skipped_columns': ['mother_name'],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await OnlineStudentRepository(client)
        .mergeLinkedStudentSensitiveData(
      'service-2',
      'membership-1',
      const {'father_job': 'مهندس'},
    );

    expect(result, isA<LinkedStudentSensitiveMergeResult>());
    expect(result.created, isFalse);
    expect(result.filledColumns, ['father_job']);
    expect(result.skippedColumns, ['mother_name']);
    expect(jsonDecode(requestBody!)['p_service_id'], 'service-2');
    expect(jsonDecode(requestBody!)['p_membership_id'], 'membership-1');
    expect(jsonDecode(requestBody!)['p_data'], {'father_job': 'مهندس'});
  });

  test('merge authorization errors have an Arabic message and preserve cause', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async => http.Response(
        jsonEncode({
          'code': '42501',
          'message': 'permission denied for function merge_linked_student_sensitive_data',
          'details': null,
          'hint': null,
        }),
        403,
        headers: {'content-type': 'application/json'},
      )),
    );
    addTearDown(client.dispose);

    await expectLater(
      OnlineStudentRepository(client).mergeLinkedStudentSensitiveData(
        'service-2',
        'membership-1',
        const {'father_job': 'مهندس'},
      ),
      throwsA(
        isA<LinkedStudentSensitiveMergeException>()
            .having((error) => error.arabicMessage, 'Arabic message', contains('صلاحية'))
            .having((error) => error.cause, 'cause', isA<PostgrestException>()),
      ),
    );
  });
}
