import 'dart:typed_data';

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/config_provider.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../../core/sync/sync_engine_provider.dart';
import '../data/local_service_repository.dart';
import '../data/offline_first_service_repository.dart';
import '../data/online_service_repository.dart';
import '../data/supabase_service_repository.dart';
import '../domain/repositories/service_repository.dart';
import '../../../app/design/logo_palette_extractor.dart';
import '../domain/entities/service.dart';
import 'logo_picker.dart';
import '../../auth/domain/entities/session_identity.dart';
import '../../auth/domain/entities/servant_profile.dart';
import '../../auth/presentation/auth_providers.dart';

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

typedef ServiceLogoPaletteExtractor = Future<List<ServicePaletteSuggestion>>
    Function(Uint8List bytes);

final serviceLogoPaletteExtractorProvider =
    Provider<ServiceLogoPaletteExtractor>((ref) {
  return LogoPaletteExtractor.extract;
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

/// Connectivity is injectable so branding screens can be tested without plugins.
final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

/// Loads and read-through caches the service addressed by the route.
/// The local cache remains available for view-only use when connectivity drops,
/// even when the synchronization engine is disabled.
final serviceDetailsProvider = FutureProvider.family<Service?, String>(
  (ref, serviceId) async {
    final repository = ref.watch(serviceRepositoryProvider);
    final local = ref.watch(localServiceRepositoryProvider);
    try {
      final service = await repository.getService(serviceId);
      if (service != null) {
        try {
          await local.cacheService(service);
        } catch (_) {
          // The remote result is still usable if local caching is unavailable.
        }
        return service;
      }
    } catch (_) {
      // Fall back to the last locally cached service for read-only offline use.
    }
    try {
      return await local.getService(serviceId);
    } catch (_) {
      return null;
    }
  },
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
/// service repository. The first event never waits for the network.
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
    // Keep the cached branding (or default theme) while offline.
  }
});

/// Authorization mirrors private.is_overall_admin_for_service(service_id):
/// active system admins, or active overall leaders/helpers for this service.
final serviceBrandingAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final identity = await ref.watch(currentSessionIdentityProvider.future);
    return switch (identity) {
      SuperAdminIdentity(:final profile) => profile.isActive,
      ServantIdentity(:final profile) =>
        _canEditServiceBranding(profile, serviceId),
      MultiServiceServantIdentity(:final profiles) =>
        profiles.any((profile) => _canEditServiceBranding(profile, serviceId)),
      _ => false,
    };
  },
);

bool _canEditServiceBranding(ServantProfile profile, String serviceId) =>
    profile.serviceId == serviceId &&
    profile.isActive &&
    (profile.role == 'overall_leader' || profile.role == 'overall_helper');

/// Returns the session home destination when a route-level branding check fails.
String? serviceBrandingRedirectTarget(String serviceId, bool allowed) =>
    allowed ? null : '/session';

/// Injectable wrapper around the installed file_picker package.
final logoPickerProvider = Provider<LogoPicker>(
  (ref) => FilePickerLogoPicker(),
);
