import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';
import 'package:church_service_management_system/features/service/data/offline_first_service_repository.dart';
import 'package:church_service_management_system/features/service/data/supabase_service_repository.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';

class _OfflineConnectivity implements ConnectivityService {
  @override
  Future<bool> get isOnline async => false;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _UnavailableRemote extends SupabaseServiceRepository {
  _UnavailableRemote()
    : super(SupabaseClient('https://example.supabase.co', 'test-key'));

  @override
  Future<Service?> getService(String serviceId) async {
    throw StateError('offline');
  }

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async {
    throw StateError('offline');
  }
}

void main() {
  test('cached service details and logo remain readable offline', () async {
    final database = AppDatabase.forTesting();
    addTearDown(database.close);
    final local = LocalServiceRepository(database);
    const service = Service(
      id: 'service-offline',
      name: 'خدمة محفوظة',
      churchName: 'كنيسة',
      meetingStartTime: '15:00:00',
      logoPath: 'service-offline/logo.png',
      logoVersion: 42,
    );
    final logoBytes = Uint8List.fromList([1, 2, 3, 4, 5]);

    await local.cacheService(service);
    await local.cacheLogoBytes(
      serviceId: service.id,
      logoPath: service.logoPath!,
      logoVersion: service.logoVersion,
      bytes: logoBytes,
    );

    final repository = OfflineFirstServiceRepository(
      local: local,
      remote: _UnavailableRemote(),
      queue: SyncQueueRepository(database, enabled: false),
      connectivity: _OfflineConnectivity(),
    );
    final container = ProviderContainer(
      overrides: [
        localServiceRepositoryProvider.overrideWithValue(local),
        serviceRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(_OfflineConnectivity()),
        serviceBrandingReaderProvider.overrideWith(
          (ref) => ref.watch(serviceBrandingReaderImplementationProvider),
        ),
      ],
    );
    addTearDown(container.dispose);

    final loadedService = await container.read(
      serviceDetailsProvider(service.id).future,
    );
    final loadedLogo = await container.read(
      serviceLogoBytesProvider((
        service.id,
        service.logoPath!,
        service.logoVersion,
      )).future,
    );

    expect(loadedService?.name, service.name);
    expect(loadedService?.logoVersion, service.logoVersion);
    expect(loadedLogo, orderedEquals(logoBytes));
  });
}
