import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/features/service/data/supabase_service_repository.dart';

void main() {
  test('system-admin service update trims both fields and requires a matched row', () async {
    http.Request? captured;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          '[{"id":"service-1"}]',
          200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'content-range': '0-0/1',
            'content-location': '/services?id=eq.service-1',
          },
          request: request,
        );
      }),
    );
    final repository = SupabaseServiceRepository(client);

    await repository.updateServiceDetails(
      serviceId: 'service-1',
      name: '  خدمة ابتدائي  ',
      churchName: '  كنيسة العذراء  ',
    );

    expect(captured, isNotNull);
    expect(captured!.method, 'PATCH');
    expect(captured!.url.path, '/rest/v1/services');
    expect(jsonDecode(captured!.body), {
      'name': 'خدمة ابتدائي',
      'church_name': 'كنيسة العذراء',
    });
    expect(captured!.url.queryParameters['id'], 'eq.service-1');
  });

  test('system-admin service update reports a rejected or missing row', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async => http.Response(
        '[]',
        200,
        headers: {
            'content-type': 'application/json; charset=utf-8',
            'content-range': '0-0/1',
            'content-location': '/services?id=eq.service-1',
          },
        request: request,
      )),
    );
    final repository = SupabaseServiceRepository(client);

    await expectLater(
      repository.updateServiceDetails(
        serviceId: 'missing-service',
        name: 'خدمة',
        churchName: 'كنيسة',
      ),
      throwsA(isA<StateError>()),
    );
  });
}
