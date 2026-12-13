import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/config/config_provider.dart';
import 'package:church_service_management_system/core/providers/service_branding_provider.dart';

import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/auth/presentation/session_gate.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';

class _FailingServiceBrandingReader implements ServiceBrandingReader {
  int requestCount = 0;

  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) async* {
    requestCount++;
    yield null;
    throw Exception('service lookup failed');
  }

  @override
  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  }) async => Uint8List(0);
}

class _TestBrandingReader implements ServiceBrandingReader {
  _TestBrandingReader({required this.logoPath});
  final String? logoPath;

  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) async* {
    yield (
      serviceId: serviceId,
      name: 'خدمة الاختبار',
      logoPath: logoPath,
      logoVersion: 1,
      primaryColor: null,
      secondaryColor: null,
      accentColor: null,
    );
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

void main() {
  testWidgets('session gate rejects an account without an active identity', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentSessionIdentityProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('الحساب غير مرتبط بدور نشط في الخدمة.'), findsOneWidget);
  });
  testWidgets('service picker shows a clear empty state when no services are assigned', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWithValue(false),
          currentSessionIdentityProvider.overrideWith(
            (ref) async => const MultiServiceServantIdentity([]),
          ),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('لا توجد خدمات مرتبطة'), findsOneWidget);
    expect(find.text('تواصل مع مسؤول النظام لربط حسابك بخدمة.'), findsOneWidget);
  });
  testWidgets('service picker shows an error state with retry action', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentSessionIdentityProvider.overrideWith((ref) async {
            throw Exception('profile lookup failed');
          }),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('تعذر تحميل صلاحيات الحساب. تحقق من الاتصال ثم حاول مرة أخرى.'),
      findsOneWidget,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('service picker shows retry when service names cannot load', (
    tester,
  ) async {
    final brandingReader = _FailingServiceBrandingReader();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          offlineSyncEnabledProvider.overrideWithValue(false),
          serviceBrandingReaderProvider.overrideWithValue(brandingReader),
          currentSessionIdentityProvider.overrideWith(
            (ref) async => const MultiServiceServantIdentity([
              ServantProfile(
                id: 'profile-1',
                authUserId: 'user-1',
                serviceId: 'service-1',
                name: 'خادم اختبار',
                role: 'class_servant',
                accountStatus: 'active',
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(find.text('تعذر تحميل الخدمات'), findsOneWidget);
    expect(find.text('تحقق من الاتصال ثم أعد المحاولة.'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    final requestsBeforeRetry = brandingReader.requestCount;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(brandingReader.requestCount, greaterThan(requestsBeforeRetry));
    expect(find.text('تعذر تحميل الخدمات'), findsOneWidget);
  });
  testWidgets('service picker keeps the original church icon when no logo exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWithValue(false),
          serviceBrandingReaderProvider.overrideWithValue(
            _TestBrandingReader(logoPath: null),
          ),
          currentSessionIdentityProvider.overrideWith(
            (ref) async => const MultiServiceServantIdentity([
              ServantProfile(
                id: 'profile-1',
                authUserId: 'user-1',
                serviceId: 'service-1',
                name: 'خادم اختبار',
                role: 'class_servant',
                accountStatus: 'active',
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pumpAndSettle();

    final icon = tester.widget<Icon>(find.byIcon(Icons.church_rounded));
    expect(icon.size, 28);
    expect(icon.color, Theme.of(tester.element(find.byIcon(Icons.church_rounded))).colorScheme.primary);
    expect(find.text('خ'), findsNothing);
  });

  testWidgets('service picker displays the service logo when one exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineSyncEnabledProvider.overrideWithValue(false),
          serviceBrandingReaderProvider.overrideWithValue(
            _TestBrandingReader(logoPath: 'service-1/logo.png'),
          ),
          currentSessionIdentityProvider.overrideWith(
            (ref) async => const MultiServiceServantIdentity([
              ServantProfile(
                id: 'profile-1',
                authUserId: 'user-1',
                serviceId: 'service-1',
                name: 'خادم اختبار',
                role: 'class_servant',
                accountStatus: 'active',
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.church_rounded), findsNothing);
  });

}
