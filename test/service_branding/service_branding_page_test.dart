import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/app/design/logo_palette_extractor.dart';
import 'package:go_router/go_router.dart';

import 'package:church_service_management_system/app/theme.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/domain/entities/service_class.dart';
import 'package:church_service_management_system/features/service/domain/entities/stage.dart';
import 'package:church_service_management_system/features/service/domain/repositories/service_repository.dart';
import 'package:church_service_management_system/features/service/presentation/service_branding_page.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';
import 'package:church_service_management_system/features/service/presentation/logo_picker.dart';
import 'package:church_service_management_system/features/service/domain/exceptions/service_branding_exception.dart';
import 'package:church_service_management_system/features/service/domain/validators/logo_file_validator.dart';

const _serviceId = 'service-1';

Service _service({String? logoPath, String? primaryColor, String? secondaryColor, String? accentColor, PaletteSource paletteSource = PaletteSource.auto}) => Service(
  id: _serviceId,
  name: 'خدمة ابتدائي',
  churchName: 'كنيسة العذراء',
  meetingStartTime: '15:00:00',
  nameEn: 'Primary Service',
  description: 'وصف قديم',
  logoPath: logoPath,
  logoVersion: logoPath == null ? null : 1,
  primaryColor: primaryColor,
  secondaryColor: secondaryColor,
  accentColor: accentColor,
  paletteSource: paletteSource,
);

ServantProfile _profile({
  required String role,
  String serviceId = _serviceId,
  String status = 'active',
}) => ServantProfile(
  id: 'servant-$role',
  authUserId: 'user-1',
  serviceId: serviceId,
  name: 'خادم',
  role: role,
  accountStatus: status,
);

class _FakeLogoPicker implements LogoPicker {
  _FakeLogoPicker(this.file);
  final PickedLogoFile? file;

  @override
  Future<PickedLogoFile?> pickLogo() async => file;
}

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity(this.online);
  bool online;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeServiceRepository implements ServiceRepository {
  _FakeServiceRepository(this.service);

  Service service;
  int brandingUpdates = 0;
  int uploadCalls = 0;
  int removeCalls = 0;
  Object? brandingError;
  Uint8List uploadedBytes = Uint8List(0);

  @override
  Future<Service?> getService(String serviceId) async =>
      serviceId == service.id ? service : null;

  @override
  Future<void> updateBranding({
    required String serviceId,
    required String? nameEn,
    required String? description,
    required String? primaryColor,
    required String? secondaryColor,
    required String? accentColor,
    required PaletteSource paletteSource,
    bool updatePalette = true,
  }) async {
    if (brandingError != null) throw brandingError!;
    brandingUpdates++;
    service = Service(
      id: service.id,
      name: service.name,
      churchName: service.churchName,
      meetingStartTime: service.meetingStartTime,
      meetingFrequency: service.meetingFrequency,
      meetingWeekday: service.meetingWeekday,
      meetingMonthDay: service.meetingMonthDay,
      earlyAttendanceMinutes: service.earlyAttendanceMinutes,
      nameEn: nameEn,
      description: description,
      logoPath: service.logoPath,
      logoVersion: service.logoVersion,
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      accentColor: accentColor,
      paletteSource: paletteSource,
    );
  }

  @override
  Future<String> uploadLogo(
    String serviceId,
    Uint8List bytes,
    String mimeType,
  ) async {
    uploadCalls++;
    uploadedBytes = bytes;
    service = Service(
      id: service.id,
      name: service.name,
      churchName: service.churchName,
      meetingStartTime: service.meetingStartTime,
      nameEn: service.nameEn,
      description: service.description,
      logoPath: '$serviceId/logo.png',
      logoVersion: 2,
      primaryColor: service.primaryColor,
      secondaryColor: service.secondaryColor,
      accentColor: service.accentColor,
      paletteSource: service.paletteSource,
    );
    return service.logoPath!;
  }

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async =>
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  @override
  Future<void> removeLogo(String serviceId) async {
    removeCalls++;
    service = Service(
      id: service.id,
      name: service.name,
      churchName: service.churchName,
      meetingStartTime: service.meetingStartTime,
      nameEn: service.nameEn,
      description: service.description,
      logoPath: null,
      logoVersion: null,
      primaryColor: service.primaryColor,
      secondaryColor: service.secondaryColor,
      accentColor: service.accentColor,
      paletteSource: service.paletteSource,
    );
  }

  @override
  Stream<List<Stage>> watchStages(String serviceId) =>
      const Stream<List<Stage>>.empty();
  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) =>
      const Stream<List<ServiceClass>>.empty();
  @override
  Future<List<Stage>> getStages(String serviceId) async => [];
  @override
  Future<List<ServiceClass>> getClasses(String stageId) async => [];
  @override
  Future<void> deleteStage(String id) async {}
  @override
  Future<void> deleteClass(String id) async {}
  @override
  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) async {}
  @override
  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) async {}
  @override
  Future<void> refreshStages(String serviceId) async {}
  @override
  Future<void> refreshClasses(String stageId) async {}
  @override
  Future<void> refreshReportingPeriods(String serviceId) async {}
  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(
    String serviceId,
  ) async => [];
  @override
  Future<void> addReportingPeriod({
    required String serviceId,
    required String name,
    required String type,
    required String startDate,
    required String endDate,
  }) async {}
}

class _FakeServiceDetailsUpdater {
  _FakeServiceDetailsUpdater(this.repository);

  final _FakeServiceRepository repository;
  int updateServiceCalls = 0;

  Future<void> call({
    required String serviceId,
    required String name,
    required String churchName,
  }) async {
    updateServiceCalls++;
    repository.service = Service(
      id: repository.service.id,
      name: name,
      churchName: churchName,
      meetingStartTime: repository.service.meetingStartTime,
      meetingFrequency: repository.service.meetingFrequency,
      meetingWeekday: repository.service.meetingWeekday,
      meetingMonthDay: repository.service.meetingMonthDay,
      earlyAttendanceMinutes: repository.service.earlyAttendanceMinutes,
      nameEn: repository.service.nameEn,
      description: repository.service.description,
      logoPath: repository.service.logoPath,
      logoVersion: repository.service.logoVersion,
      primaryColor: repository.service.primaryColor,
      secondaryColor: repository.service.secondaryColor,
      accentColor: repository.service.accentColor,
      paletteSource: repository.service.paletteSource,
    );
  }
}
Widget _page({
  required _FakeServiceRepository repository,
  required _FakeServiceDetailsUpdater remote,
  required SessionIdentity identity,
  bool online = true,
  LogoPicker? logoPicker,
  Uint8List? cachedLogoBytes,
  ServiceLogoPaletteExtractor? paletteExtractor,
}) => ProviderScope(
  overrides: [
    serviceRepositoryProvider.overrideWithValue(repository),
    serviceDetailsUpdaterProvider.overrideWithValue(remote.call),
      serviceLogoCleanupFailedProvider.overrideWithValue(false),
    if (paletteExtractor != null)
      serviceLogoPaletteExtractorProvider.overrideWithValue(paletteExtractor),
    connectivityServiceProvider.overrideWithValue(_FakeConnectivity(online)),
    logoPickerProvider.overrideWithValue(logoPicker ?? _FakeLogoPicker(null)),
    currentSessionIdentityProvider.overrideWith((ref) async => identity),
    serviceDetailsProvider(_serviceId).overrideWith(
      (ref) async => repository.service,
    ),
    serviceLogoBytesProvider((_serviceId, 'service-1/logo.png', 1)).overrideWith(
      (ref) async => cachedLogoBytes ?? repository.downloadLogoBytes('service-1/logo.png'),
    ),
    serviceLogoBytesProvider((_serviceId, 'service-1/logo.png', 2)).overrideWith(
      (ref) async => cachedLogoBytes ?? repository.downloadLogoBytes('service-1/logo.png'),
    ),
  ],
  child: MaterialApp(
    theme: buildAppTheme(),
    home: const ServiceBrandingPage(serviceId: _serviceId),
  ),
);

Future<void> _pumpPage(WidgetTester tester, Widget child) async {
  if (tester.view.physicalSize != const Size(1200, 1800)) {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }
  await tester.pumpWidget(child);
}

Future<Uint8List> _solidLogoPng(Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 32, 32),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(32, 32);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  testWidgets('active overall leader can open the branding editor', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_leader')),
      ),
    );
    await tester.pumpAndSettle();
    if (find.byKey(const Key('branding_save')).evaluate().isEmpty) {
      final pageContext = tester.element(find.byType(ServiceBrandingPage));
      final container = ProviderScope.containerOf(pageContext);
      debugPrint('BRANDING_DIAGNOSTIC access: ${container.read(serviceBrandingAccessProvider(_serviceId))}');
      debugPrint('BRANDING_DIAGNOSTIC details: ${container.read(serviceDetailsProvider(_serviceId))}');
      debugPrint('BRANDING_DIAGNOSTIC repository: ${container.read(serviceRepositoryProvider).runtimeType}');
      debugPrint('BRANDING_DIAGNOSTIC load error visible: ${find.text('تعذر تحميل بيانات الخدمة').evaluate().length}');
      debugDumpApp();
    }
    expect(find.text('بيانات الخدمة'), findsOneWidget);
    expect(find.byKey(const Key('branding_save')), findsOneWidget);
  });

  testWidgets('active overall helper can open the branding editor', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_helper')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بيانات الخدمة'), findsOneWidget);
    expect(find.byKey(const Key('branding_save')), findsOneWidget);
  });

  testWidgets('active system admin can open the branding editor', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: const SuperAdminIdentity(
          SystemAdminProfile(
            id: 'admin-1',
            authUserId: 'admin-user',
            status: 'active',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بيانات الخدمة'), findsOneWidget);
    expect(find.byKey(const Key('branding_save')), findsOneWidget);
  });

  testWidgets('active leader for another service is denied', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(
          _profile(role: 'overall_leader', serviceId: 'different-service'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('لا تملك صلاحية تعديل بيانات الخدمة'), findsOneWidget);
    expect(find.byKey(const Key('branding_save')), findsNothing);
  });

  testWidgets('unauthorized direct route redirects to the session home', (tester) async {
    final container = ProviderContainer(
      overrides: [
        currentSessionIdentityProvider.overrideWith(
          (ref) async => ServantIdentity(_profile(role: 'class_leader')),
        ),
      ],
    );
    final router = GoRouter(
      initialLocation: '/service/$_serviceId/settings/branding',
      routes: [
        GoRoute(
          path: '/service/:serviceId/settings/branding',
          redirect: (context, state) async {
            final serviceId = state.pathParameters['serviceId'];
            if (serviceId == null) return '/session';
            final allowed = await container.read(
              serviceBrandingAccessProvider(serviceId).future,
            );
            return serviceBrandingRedirectTarget(serviceId, allowed);
          },
          builder: (context, state) => const Scaffold(body: Text('branding')),
        ),
        GoRoute(
          path: '/session',
          builder: (context, state) => const Scaffold(body: Text('session home')),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/session');
    expect(find.text('session home'), findsOneWidget);
    router.dispose();
    container.dispose();
  });

  testWidgets('Arabic name and English details save through existing update path', (tester) async {
    final repository = _FakeServiceRepository(_service());
    final remote = _FakeServiceDetailsUpdater(repository);
    await _pumpPage(tester, _page(
        repository: repository,
        remote: remote,
        identity: ServantIdentity(_profile(role: 'overall_leader')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('branding_arabic_name')),
      'خدمة جديدة',
    );
    await tester.enterText(
      find.byKey(const Key('branding_english_name')),
      'New Service',
    );
    await tester.enterText(
      find.byKey(const Key('branding_description')),
      'وصف جديد للخدمة',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();

    expect(remote.updateServiceCalls, 1);
    expect(repository.brandingUpdates, 1);
    expect(repository.service.name, 'خدمة جديدة');
    expect(repository.service.nameEn, 'New Service');
    expect(repository.service.description, 'وصف جديد للخدمة');
    expect(find.text('تم حفظ بيانات الخدمة بنجاح.'), findsOneWidget);
  });

  testWidgets('empty Arabic name is rejected before repository calls', (tester) async {
    final repository = _FakeServiceRepository(_service());
    final remote = _FakeServiceDetailsUpdater(repository);
    await _pumpPage(tester, _page(
        repository: repository,
        remote: remote,
        identity: ServantIdentity(_profile(role: 'overall_leader')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('branding_arabic_name')), '');
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();

    expect(find.text('اسم الخدمة مطلوب.'), findsOneWidget);
    expect(remote.updateServiceCalls, 0);
    expect(repository.brandingUpdates, 0);
  });

  testWidgets('offline banner is visible and editing and save are disabled', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_helper')),
        online: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('branding_offline_banner')), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.byKey(const Key('branding_save')),
    );
    expect(save.onPressed, isNull);
    final name = tester.widget<TextFormField>(
      find.byKey(const Key('branding_arabic_name')),
    );
    expect(name.enabled, isFalse);
  });

  testWidgets('offline repository exception is shown as a friendly Arabic message', (tester) async {
    final repository = _FakeServiceRepository(_service())
      ..brandingError = const ServiceBrandingOfflineException();
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_leader')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('branding_english_name')),
      'Changed',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(
      find.text('لا يمكن تعديل بيانات الخدمة أو رفع الشعار دون اتصال بالإنترنت.'),
      findsOneWidget,
    );
  });

  testWidgets('branding validation exception is mapped to Arabic', (tester) async {
    final repository = _FakeServiceRepository(_service())
      ..brandingError = const ServiceBrandingValidationException(
        'Logo format is invalid.',
      );
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_leader')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('branding_english_name')),
      'Changed',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(
      find.text('اختر صورة PNG أو JPG أو WebP لا يتجاوز حجمها 2 ميجابايت.'),
      findsOneWidget,
    );
  });

  testWidgets('picked logo is uploaded only after Save', (tester) async {
    final repository = _FakeServiceRepository(_service());
    final remote = _FakeServiceDetailsUpdater(repository);
    final png = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ]);
    await _pumpPage(tester, _page(
        repository: repository,
        remote: remote,
        identity: ServantIdentity(_profile(role: 'overall_helper')),
        logoPicker: _FakeLogoPicker(
          PickedLogoFile(name: 'new-logo.png', bytes: png),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_choose_logo')));
    await tester.pumpAndSettle();
    expect(repository.uploadCalls, 0);
    expect(find.text('الصورة المختارة: new-logo.png'), findsOneWidget);

    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(repository.uploadCalls, 1);
    expect(repository.uploadedBytes, orderedEquals(png));
  });

  testWidgets('invalid picked logo type is rejected before upload', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_helper')),
        logoPicker: _FakeLogoPicker(
          PickedLogoFile(
            name: 'not-a-logo.gif',
            bytes: Uint8List.fromList([1, 2, 3]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_choose_logo')));
    await tester.pumpAndSettle();
    expect(
      find.text('اختر صورة بصيغة PNG أو JPG أو WebP فقط.'),
      findsOneWidget,
    );
    expect(repository.uploadCalls, 0);
  });

  testWidgets('oversized picked logo is rejected before upload', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
        repository: repository,
        remote: _FakeServiceDetailsUpdater(repository),
        identity: ServantIdentity(_profile(role: 'overall_helper')),
        logoPicker: _FakeLogoPicker(
          PickedLogoFile(
            name: 'large.png',
            bytes: Uint8List(LogoFileValidator.maxBytes + 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_choose_logo')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا يتجاوز حجم الشعار 2 ميجابايت.'), findsOneWidget);
    expect(repository.uploadCalls, 0);
  });

  testWidgets('remove logo requires confirmation and is applied on save', (tester) async {
    final repository = _FakeServiceRepository(
      _service(logoPath: 'service-1/logo.png'),
    );
    final remote = _FakeServiceDetailsUpdater(repository);
    await _pumpPage(tester, _page(
        repository: repository,
        remote: remote,
        identity: ServantIdentity(_profile(role: 'overall_helper')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_remove_logo')));
    await tester.pumpAndSettle();
    expect(find.text('إزالة شعار الخدمة؟'), findsOneWidget);
    expect(repository.removeCalls, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'إزالة الشعار'));
    await tester.pumpAndSettle();
    expect(repository.removeCalls, 0);

    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(repository.removeCalls, 1);
  });
  testWidgets('palette suggestions appear and selecting one fills the color fields', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('branding_palette_suggestion_0')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('branding_palette_suggestion_0')));
    await tester.tap(find.byKey(const Key('branding_palette_suggestion_0')));
    await tester.pumpAndSettle();
    final primary = tester.widget<TextField>(
      find.byKey(const Key('branding_palette_hex_primary')),
    );
    expect(primary.controller!.text, startsWith('#'));
    expect(primary.controller!.text, hasLength(7));
  });

  testWidgets('manual palette edit is saved with manual source', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('branding_palette_hex_primary')),
      '#123456',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();

    expect(repository.service.primaryColor, '#123456');
    expect(repository.service.paletteSource, PaletteSource.manual);
  });

  testWidgets('low contrast warns and auto-fix reaches WCAG AA', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('branding_palette_hex_primary')),
      '#FFFFFF',
    );
    await tester.pumpAndSettle();
    expect(find.text('التباين أقل من 4.5:1'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('branding_english_name')),
      'Must not save invalid palette',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(repository.brandingUpdates, 0);
    expect(find.text('راجع صيغ HEX وتباين الألوان قبل الحفظ.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('branding_palette_fix_primary')));
    await tester.pumpAndSettle();
    expect(find.text('التباين أقل من 4.5:1'), findsNothing);
  });

  testWidgets('reset returns to null Warm Navy defaults and auto source', (tester) async {
    final repository = _FakeServiceRepository(_service(
      primaryColor: '#123456',
      secondaryColor: '#234567',
      accentColor: '#345678',
      paletteSource: PaletteSource.manual,
    ));
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_palette_reset')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('branding_palette_hex_primary'))).controller!.text,
      isEmpty,
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(repository.service.primaryColor, isNull);
    expect(repository.service.secondaryColor, isNull);
    expect(repository.service.accentColor, isNull);
    expect(repository.service.paletteSource, PaletteSource.auto);
  });

  testWidgets('offline palette preview remains visible while palette editing is disabled', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_helper')),
      online: false,
    ));
    await tester.pumpAndSettle();

    expect(find.text('الوضع فاتح'), findsOneWidget);
    expect(find.text('الوضع داكن'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('branding_palette_hex_primary'))).enabled,
      isFalse,
    );
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('branding_palette_reextract'))).onPressed,
      isNotNull,
    );
  });

  testWidgets('logo change prompts for new suggestions without overwriting saved colors', (tester) async {
    final original = _service(
      primaryColor: '#123456',
      secondaryColor: '#B8860B',
      accentColor: '#0F766E',
      paletteSource: PaletteSource.auto,
    );
    final repository = _FakeServiceRepository(original);
    final pngHeader = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ]);
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
      logoPicker: _FakeLogoPicker(PickedLogoFile(name: 'new.png', bytes: pngHeader)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('branding_choose_logo')));
    await tester.pumpAndSettle();
    expect(find.text('تغيّر شعار الخدمة. هل تريد استخراج اقتراحات ألوان جديدة؟'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('branding_palette_hex_primary'))).controller!.text,
      '#123456',
    );
    expect(repository.service.primaryColor, '#123456');

    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();
    expect(repository.service.logoPath, 'service-1/logo.png');
    expect(find.text('تغيّر شعار الخدمة. هل تريد استخراج اقتراحات ألوان جديدة؟'), findsOneWidget);
    expect(repository.service.primaryColor, '#123456');
  });

  testWidgets('saving a selected suggestion sends all three colors with auto source', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('branding_palette_suggestion_0')));
    await tester.tap(find.byKey(const Key('branding_palette_suggestion_0')));
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();

    expect(repository.service.primaryColor, isNotNull);
    expect(repository.service.secondaryColor, isNotNull);
    expect(repository.service.accentColor, isNotNull);
    expect(repository.service.paletteSource, PaletteSource.auto);
  });

  testWidgets('invalid HEX input is rejected before save', (tester) async {
    final repository = _FakeServiceRepository(_service());
    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_leader')),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('branding_palette_hex_primary')),
      '#12GG00',
    );
    await tester.enterText(
      find.byKey(const Key('branding_english_name')),
      'Text change',
    );
    await tester.tap(find.byKey(const Key('branding_save')));
    await tester.pumpAndSettle();

    expect(repository.brandingUpdates, 0);
    expect(find.text('راجع صيغ HEX وتباين الألوان قبل الحفظ.'), findsOneWidget);
  });

  testWidgets('cached logo bytes generate suggestions while offline', (tester) async {
    final repository = _FakeServiceRepository(
      _service(logoPath: 'service-1/logo.png'),
    );
    final imageAndSuggestions = await tester.runAsync(() async {
      final bytes = await _solidLogoPng(
        const Color(0xFF173A72),
      ).timeout(const Duration(seconds: 15));
      final suggestions = await LogoPaletteExtractor.extract(bytes).timeout(
        const Duration(seconds: 30),
      );
      return (bytes, suggestions);
    });
    expect(imageAndSuggestions, isNotNull);
    final cachedBytes = imageAndSuggestions!.$1;
    final extractedSuggestions = imageAndSuggestions.$2;
    expect(extractedSuggestions, isNotEmpty);

    await _pumpPage(tester, _page(
      repository: repository,
      remote: _FakeServiceDetailsUpdater(repository),
      identity: ServantIdentity(_profile(role: 'overall_helper')),
      online: false,
      cachedLogoBytes: cachedBytes,
      paletteExtractor: (bytes) async {
        expect(bytes, orderedEquals(cachedBytes));
        return extractedSuggestions;
      },
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('branding_palette_suggestion_0')), findsOneWidget);
    expect(find.textContaining('لا تتوفر صورة شعار'), findsNothing);
    expect(find.text('الوضع فاتح'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 60)));

}
