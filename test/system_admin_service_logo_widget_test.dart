import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/core/network/supabase_client_provider.dart';
import 'package:church_service_management_system/core/providers/service_branding_provider.dart';
import 'package:church_service_management_system/features/auth/presentation/system_admin_home_page.dart';

class _BrandingReader implements ServiceBrandingReader {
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

Widget _buildAdminPage({String? logoPath}) {
  final client = SupabaseClient(
    'http://localhost:54321',
    'test-anon-key',
    httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/services')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'service-1',
              'name': 'خدمة الاختبار',
              'church_name': 'كنيسة الاختبار',
              'meeting_start_time': '15:00:00',
              'logo_path': logoPath,
              'logo_version': logoPath == null ? null : 1,
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/servant_registration_requests')) {
        return http.Response('[]', 200, headers: {'content-type': 'application/json'});
      }
      return http.Response('[]', 200, headers: {'content-type': 'application/json'});
    }),
  );
  return ProviderScope(
    overrides: [
      supabaseClientProvider.overrideWithValue(client),
      serviceBrandingReaderProvider.overrideWithValue(_BrandingReader()),
    ],
    child: const MaterialApp(home: SystemAdminHomePage()),
  );
}

void main() {
  testWidgets('system admin card keeps the original 24px church icon without a logo', (
    tester,
  ) async {
    await tester.pumpWidget(_buildAdminPage());
    await tester.pumpAndSettle();

    final card = find.byKey(const Key('admin_service_service-1'));
    final iconFinder = find.descendant(
      of: card,
      matching: find.byIcon(Icons.church_rounded),
    );
    final icon = tester.widget<Icon>(iconFinder);
    expect(icon.size, 24);
    expect(
      icon.color,
      Theme.of(tester.element(iconFinder)).colorScheme.primary,
    );
    expect(find.text('خ'), findsNothing);
  });

  testWidgets('system admin card displays the service logo when one exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildAdminPage(logoPath: 'service-1/logo.png'),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const Key('admin_service_service-1'));
    expect(find.descendant(of: card, matching: find.byType(Image)), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.church_rounded)),
      findsNothing,
    );
  });
}
