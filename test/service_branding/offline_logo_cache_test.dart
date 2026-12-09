import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';

void main() {
  late AppDatabase database;
  late LocalServiceRepository local;

  setUp(() {
    database = AppDatabase.forTesting();
    local = LocalServiceRepository(database);
  });

  tearDown(() async => database.close());

  test('cached logo bytes remain readable without network access', () async {
    const service = Service(
      id: 'offline-logo',
      name: 'خدمة',
      churchName: 'كنيسة',
      meetingStartTime: '15:00:00',
      logoPath: 'offline-logo/logo.jpg',
      logoVersion: 300,
    );
    final bytes = Uint8List.fromList([1, 2, 3, 4]);

    await local.cacheService(service);
    await local.cacheLogoBytes(
      serviceId: service.id,
      logoPath: service.logoPath!,
      logoVersion: service.logoVersion,
      bytes: bytes,
    );

    expect(
      await local.getLogoBytes(service.logoPath!),
      orderedEquals(bytes),
    );
  });
}
