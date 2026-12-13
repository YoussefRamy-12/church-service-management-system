import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/config_provider.dart';
import '../../core/database/database_provider.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/network/connectivity_service_impl.dart';
import '../../core/network/supabase_client_provider.dart';
import '../../core/sync/sync_engine_provider.dart';
import '../../features/service/data/local_service_repository.dart';
import '../../features/service/data/offline_first_service_repository.dart';
import '../../features/service/data/online_service_repository.dart';
import '../../features/service/data/supabase_service_repository.dart';
import '../../features/service/domain/entities/service.dart';
import '../../features/service/domain/repositories/service_repository.dart';

final localServiceRepositoryProvider = Provider<LocalServiceRepository>((ref) {
  return LocalServiceRepository(ref.watch(appDatabaseProvider));
});

final remoteServiceRepositoryProvider = Provider<SupabaseServiceRepository>((
  ref,
) {
  return SupabaseServiceRepository(ref.watch(supabaseClientProvider));
});

typedef ServiceDetailsUpdater = Future<void> Function({
  required String serviceId,
  required String name,
  required String churchName,
});

final serviceDetailsUpdaterProvider = Provider<ServiceDetailsUpdater>((ref) {
  return ref.watch(remoteServiceRepositoryProvider).updateServiceDetails;
});

final serviceLogoCleanupFailedProvider = Provider<bool>((ref) {
  return ref.watch(remoteServiceRepositoryProvider).lastLogoCleanupFailed;
});

final serviceRepositoryProvider = Provider<ServiceRepository>((ref) {
  final offlineEnabled = ref.watch(offlineSyncEnabledProvider);
  if (!offlineEnabled) {
    return OnlineServiceRepository(
      remote: ref.watch(remoteServiceRepositoryProvider),
      client: ref.watch(supabaseClientProvider),
    );
  }
  return OfflineFirstServiceRepository(
    local: ref.watch(localServiceRepositoryProvider),
    remote: ref.watch(remoteServiceRepositoryProvider),
    queue: ref.watch(syncQueueRepositoryProvider),
  );
});

/// Connectivity is injectable so shared branding widgets can be tested without
/// platform plugins.
final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

/// Reads the current logo revision from cache first, refreshes it online when
/// stale, and continues serving the last cached bytes while offline.
final serviceLogoBytesProvider = FutureProvider.family<
    Uint8List,
    (String serviceId, String logoPath, int? logoVersion)>((ref, source) async {
  final (serviceId, logoPath, logoVersion) = source;
  final online = await ref.watch(connectivityServiceProvider).isOnline;
  LocalServiceRepository? local;
  try {
    final localRepository = ref.watch(localServiceRepositoryProvider);
    local = localRepository;
    final metadata = await localRepository.getLogoCacheMetadata(serviceId);
    final cached = await localRepository.getLogoBytes(logoPath);
    final cacheMatches = metadata?['logo_path'] == logoPath &&
        metadata?['logo_version'] == logoVersion;
    if (cached != null && (!online || cacheMatches)) return cached;
  } catch (_) {
    // Continue with the repository path if the optional cache is unavailable.
  }

  final bytes = await ref
      .watch(serviceRepositoryProvider)
      .downloadLogoBytes(logoPath);
  try {
    await local?.cacheLogoBytes(
      serviceId: serviceId,
      logoPath: logoPath,
      logoVersion: logoVersion,
      bytes: bytes,
    );
  } catch (_) {
    // Rendering the downloaded logo should not depend on cache write success.
  }
  return bytes;
});

typedef ServiceThemeBranding = ({
  String serviceId,
  String name,
  String? logoPath,
  int? logoVersion,
  String? primaryColor,
  String? secondaryColor,
  String? accentColor,
});

ServiceThemeBranding _themeBrandingFromService(Service service) => (
  serviceId: service.id,
  name: service.name,
  logoPath: service.logoPath,
  logoVersion: service.logoVersion,
  primaryColor: service.primaryColor,
  secondaryColor: service.secondaryColor,
  accentColor: service.accentColor,
);

/// Streams cached branding immediately, then refreshes it from the configured
/// service repository. Cached branding remains usable when the network fails.
final serviceThemeBrandingProvider =
    StreamProvider.family<ServiceThemeBranding?, String>((ref, serviceId) async* {
  final local = ref.watch(localServiceRepositoryProvider);

  Service? cached;
  try {
    cached = await local.getService(serviceId);
  } catch (_) {
    // A missing or unavailable cache must not block the default theme.
  }
  final cachedBranding = cached == null
      ? null
      : _themeBrandingFromService(cached);
  yield cachedBranding;

  try {
    final latest = await ref.read(serviceRepositoryProvider).getService(serviceId);
    if (latest != null) {
      try {
        await local.cacheService(latest);
      } catch (_) {
        // The remote branding remains usable even if caching fails.
      }
      final latestBranding = _themeBrandingFromService(latest);
      if (latestBranding != cachedBranding) yield latestBranding;
    }
  } catch (_) {
    // With a cache, keep serving it. Without one, surface the failure so
    // service selection can offer an explicit retry while the theme falls back.
    if (cached == null) rethrow;
  }
});
