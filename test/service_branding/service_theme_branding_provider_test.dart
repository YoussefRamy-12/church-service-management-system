import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';
import 'package:church_service_management_system/features/service/data/offline_first_service_repository.dart';
import 'package:church_service_management_system/features/service/data/supabase_service_repository.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';

Service _service(String color) => Service(
  id: 'cached-service',
  name: 'خدمة مخزنة',
  churchName: 'كنيسة الاختبار',
  meetingStartTime: '15:00',
  primaryColor: color,
  logoPath: 'cached-service/logo.png',
  logoVersion: 1,
);

class _SlowRemoteRepository extends SupabaseServiceRepository {
  _SlowRemoteRepository()
      : super(SupabaseClient('https://example.supabase.co', 'test-key'));

  final Completer<Service?> response = Completer<Service?>();

  @override
  Future<Service?> getService(String serviceId) => response.future;

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async =>
      throw StateError('logo download is not needed by this test');
}

void main() {
  test('emits cached branding before waiting for the remote refresh', () async {
    final database = AppDatabase.forTesting();
    addTearDown(database.close);
    final local = LocalServiceRepository(database);
    await local.cacheService(_service('#2457A6'));
    final remote = _SlowRemoteRepository();
    final repository = OfflineFirstServiceRepository(
      local: local,
      remote: remote,
      queue: SyncQueueRepository(database, enabled: false),
    );
    final container = ProviderContainer(
      overrides: [
        localServiceRepositoryProvider.overrideWithValue(local),
        serviceRepositoryProvider.overrideWithValue(repository),
        serviceBrandingReaderProvider.overrideWith(
          (ref) => ref.watch(serviceBrandingReaderImplementationProvider),
        ),
      ],
    );
    addTearDown(container.dispose);

    final cachedValue = Completer<ServiceThemeBranding?>();
    final refreshedValue = Completer<ServiceThemeBranding?>();
    final subscription = container.listen(
      serviceThemeBrandingProvider('cached-service'),
      (previous, next) {
        final value = next.hasValue ? next.value : null;
        if (value?.primaryColor == '#2457A6' && !cachedValue.isCompleted) {
          cachedValue.complete(value);
        }
        if (value?.primaryColor == '#8A3C72' && !refreshedValue.isCompleted) {
          refreshedValue.complete(value);
        }
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    final cached = await cachedValue.future.timeout(
      const Duration(seconds: 2),
    );
    expect(cached?.primaryColor, '#2457A6');
    expect(remote.response.isCompleted, isFalse);

    remote.response.complete(_service('#8A3C72'));
    final refreshed = await refreshedValue.future.timeout(
      const Duration(seconds: 2),
    );
    expect(refreshed?.primaryColor, '#8A3C72');
  });

  test('uses the default-theme fallback when no cached branding exists', () async {
    final database = AppDatabase.forTesting();
    addTearDown(database.close);
    final local = LocalServiceRepository(database);
    final remote = _SlowRemoteRepository();
    final repository = OfflineFirstServiceRepository(
      local: local,
      remote: remote,
      queue: SyncQueueRepository(database, enabled: false),
    );
    final container = ProviderContainer(
      overrides: [
        localServiceRepositoryProvider.overrideWithValue(local),
        serviceRepositoryProvider.overrideWithValue(repository),
        serviceBrandingReaderProvider.overrideWith(
          (ref) => ref.watch(serviceBrandingReaderImplementationProvider),
        ),
      ],
    );
    addTearDown(container.dispose);

    final noCache = Completer<bool>();
    final subscription = container.listen(
      serviceThemeBrandingProvider('missing-service'),
      (previous, next) {
        if (next.hasValue && next.value == null && !noCache.isCompleted) {
          noCache.complete(true);
        }
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    expect(
      await noCache.future.timeout(const Duration(seconds: 2)),
      isTrue,
    );
    expect(remote.response.isCompleted, isFalse);
    remote.response.completeError(StateError('offline'));
  });
}
