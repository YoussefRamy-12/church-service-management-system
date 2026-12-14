import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';
import 'package:church_service_management_system/features/service/data/offline_first_service_repository.dart';
import 'package:church_service_management_system/features/service/data/supabase_service_repository.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';

void main() {
  late AppDatabase database;
  late LocalServiceRepository local;
  late _FakeRemote remote;
  late _FakeConnectivity connectivity;
  late OfflineFirstServiceRepository repository;

  setUp(() {
    database = AppDatabase.forTesting();
    local = LocalServiceRepository(database);
    remote = _FakeRemote();
    connectivity = _FakeConnectivity();
    repository = OfflineFirstServiceRepository(
      local: local,
      remote: remote,
      queue: SyncQueueRepository(database, enabled: false),
      connectivity: connectivity,
    );
  });

  tearDown(() async => database.close());

  const servicePath = 'service-1/logo.png';
  const cachedService = Service(
    id: 'service-1',
    name: 'خدمة',
    churchName: 'كنيسة',
    meetingStartTime: '15:00:00',
    logoPath: servicePath,
    logoVersion: 100,
  );

  test('same path with a newer remote version replaces cached bytes', () async {
    await local.cacheService(cachedService);
    await local.cacheLogoBytes(
      serviceId: cachedService.id,
      logoPath: servicePath,
      logoVersion: 100,
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    remote.service = cachedService.copyWith(logoVersion: 101);
    remote.downloadedBytes = Uint8List.fromList([9, 8, 7]);

    await repository.getService(cachedService.id);

    expect(remote.downloadCount, 1);
    expect(
      await local.getLogoBytes(servicePath),
      orderedEquals([9, 8, 7]),
    );
    expect(
      (await local.getLogoCacheMetadata(cachedService.id))?['logo_version'],
      101,
    );
  });

  test('same path and version reuses cached bytes without downloading', () async {
    await local.cacheService(cachedService);
    await local.cacheLogoBytes(
      serviceId: cachedService.id,
      logoPath: servicePath,
      logoVersion: 100,
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    remote.service = cachedService;
    remote.downloadedBytes = Uint8List.fromList([9, 8, 7]);

    await repository.getService(cachedService.id);

    expect(remote.downloadCount, 0);
    expect(
      await local.getLogoBytes(servicePath),
      orderedEquals([1, 2, 3]),
    );
  });

  test('offline request serves previously cached logo bytes', () async {
    await local.cacheService(cachedService);
    await local.cacheLogoBytes(
      serviceId: cachedService.id,
      logoPath: servicePath,
      logoVersion: 100,
      bytes: Uint8List.fromList([4, 5, 6]),
    );
    connectivity.online = false;

    expect(
      await repository.downloadLogoBytes(servicePath),
      orderedEquals([4, 5, 6]),
    );
    expect(remote.downloadCount, 0);
  });
}

class _FakeConnectivity implements ConnectivityService {
  bool online = true;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeRemote extends SupabaseServiceRepository {
  _FakeRemote() : super(SupabaseClient('https://example.supabase.co', 'test-key'));

  Service? service;
  Uint8List downloadedBytes = Uint8List(0);
  int downloadCount = 0;

  @override
  Future<Service?> getService(String serviceId) async => service;

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async {
    downloadCount++;
    return downloadedBytes;
  }
}
