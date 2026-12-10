import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';

void main() {
  late AppDatabase database;
  late LocalServiceRepository repository;

  setUp(() {
    database = AppDatabase.forTesting();
    repository = LocalServiceRepository(database);
  });

  tearDown(() async => database.close());

  test('service branding metadata and logo bytes round-trip through Drift', () async {
    const service = Service(
      id: 'service-branding-1',
      name: 'خدمة ابتدائي',
      churchName: 'كنيسة',
      meetingStartTime: '15:00:00',
      meetingFrequency: 'weekly',
      meetingWeekday: 5,
      meetingMonthDay: 1,
      earlyAttendanceMinutes: 15,
      nameEn: 'Primary Service',
      description: 'وصف الخدمة',
      logoPath: 'service-branding-1/logo.png',
      logoVersion: 1765300000000000,
      primaryColor: '#112233',
      secondaryColor: '#445566',
      accentColor: '#778899',
      paletteSource: PaletteSource.manual,
    );

    await repository.cacheService(service);
    final cached = await repository.getService(service.id);

    expect(cached?.nameEn, service.nameEn);
    expect(cached?.description, service.description);
    expect(cached?.logoPath, service.logoPath);
    expect(cached?.logoVersion, service.logoVersion);
    expect(cached?.primaryColor, service.primaryColor);
    expect(cached?.secondaryColor, service.secondaryColor);
    expect(cached?.accentColor, service.accentColor);
    expect(cached?.paletteSource, PaletteSource.manual);
    expect(cached?.meetingStartTime, '15:00:00');
    expect(cached?.meetingFrequency, 'weekly');

    final logoBytes = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
    await repository.cacheLogoBytes(
      serviceId: service.id,
      logoPath: service.logoPath!,
      logoVersion: service.logoVersion,
      bytes: logoBytes,
    );

    expect(
      await repository.getLogoBytes(service.logoPath!),
      orderedEquals(logoBytes),
    );

    final replacementBytes = Uint8List.fromList([9, 8, 7]);
    expect(
      (await repository.getLogoCacheMetadata(service.id))?['logo_version'],
      service.logoVersion,
    );

    await repository.cacheLogoBytes(
      serviceId: service.id,
      logoPath: service.logoPath!,
      logoVersion: service.logoVersion! + 1,
      bytes: replacementBytes,
    );
    expect(
      await repository.getLogoBytes(service.logoPath!),
      orderedEquals(replacementBytes),
    );
    expect(
      (await repository.getLogoCacheMetadata(service.id))?['logo_version'],
      service.logoVersion! + 1,
    );
    expect(
      (await repository.getLogoCacheMetadata(service.id))?['logo_version'],
      service.logoVersion! + 1,
    );
    expect(
      await repository.getServiceIdForLogoPath(service.logoPath!),
      service.id,
    );
  });

  test('legacy cached services retain default branding values', () async {
    await repository.cacheService(
      const Service(
        id: 'legacy-service',
        name: 'خدمة قديمة',
        churchName: 'كنيسة',
        meetingStartTime: '14:00:00',
      ),
    );

    final cached = await repository.getService('legacy-service');
    expect(cached?.name, 'خدمة قديمة');
    expect(cached?.nameEn, isNull);
    expect(cached?.paletteSource, PaletteSource.auto);
  });
}
