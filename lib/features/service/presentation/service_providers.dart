import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/logo_palette_extractor.dart';
import '../../../core/config/config_provider.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../../core/providers/service_branding_provider.dart';
import '../../../core/sync/sync_engine_provider.dart';
import '../data/local_service_repository.dart';
import '../data/offline_first_service_repository.dart';
import '../data/online_service_repository.dart';
import '../data/supabase_service_repository.dart';
import '../domain/entities/service.dart';
import '../domain/repositories/service_repository.dart';
import 'logo_picker.dart';
import '../../auth/domain/entities/session_identity.dart';
import '../../auth/domain/entities/servant_profile.dart';
import '../../auth/presentation/auth_providers.dart';

export '../../../core/providers/service_branding_provider.dart';

final localServiceRepositoryProvider = Provider<LocalServiceRepository>((ref) {
  return LocalServiceRepository(ref.watch(appDatabaseProvider));
});

final remoteServiceRepositoryProvider = Provider<SupabaseServiceRepository>((
  ref,
) {
  return SupabaseServiceRepository(ref.watch(supabaseClientProvider));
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

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final serviceLogoCleanupFailedProvider = Provider<bool>((ref) {
  return ref.watch(remoteServiceRepositoryProvider).lastLogoCleanupFailed;
});

final serviceDetailsUpdaterImplementationProvider =
    Provider<ServiceDetailsUpdater>((ref) {
  return ref.watch(remoteServiceRepositoryProvider).updateServiceDetails;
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

class _ServiceBrandingReader implements ServiceBrandingReader {
  const _ServiceBrandingReader({
    required this.local,
    required this.repository,
    required this.connectivity,
  });

  final LocalServiceRepository local;
  final ServiceRepository repository;
  final ConnectivityService connectivity;

  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) async* {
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
      final latest = await repository.getService(serviceId);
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
      if (cached == null) rethrow;
    }
  }

  @override
  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  }) async {
    final online = await connectivity.isOnline;
    try {
      final metadata = await local.getLogoCacheMetadata(serviceId);
      final cached = await local.getLogoBytes(logoPath);
      final cacheMatches = metadata?['logo_path'] == logoPath &&
          metadata?['logo_version'] == logoVersion;
      if (cached != null && (!online || cacheMatches)) return cached;
    } catch (_) {
      // Continue with the repository path if the optional cache is unavailable.
    }

    final bytes = await repository.downloadLogoBytes(logoPath);
    try {
      await local.cacheLogoBytes(
        serviceId: serviceId,
        logoPath: logoPath,
        logoVersion: logoVersion,
        bytes: bytes,
      );
    } catch (_) {
      // Rendering the downloaded logo should not depend on cache write success.
    }
    return bytes;
  }
}

final serviceBrandingReaderImplementationProvider =
    Provider<ServiceBrandingReader>((ref) {
  return _ServiceBrandingReader(
    local: ref.watch(localServiceRepositoryProvider),
    repository: ref.watch(serviceRepositoryProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  );
});

final serviceDetailsProvider = FutureProvider.family<Service?, String>(
  (ref, serviceId) async {
    final repository = ref.watch(serviceRepositoryProvider);
    final local = ref.watch(localServiceRepositoryProvider);
    try {
      final service = await repository.getService(serviceId);
      if (service != null) {
        try {
          await local.cacheService(service);
        } catch (_) {}
        return service;
      }
    } catch (_) {}
    try {
      return await local.getService(serviceId);
    } catch (_) {
      return null;
    }
  },
);

typedef ServiceLogoPaletteExtractor = Future<List<ServicePaletteSuggestion>>
    Function(Uint8List bytes);

final serviceLogoPaletteExtractorProvider =
    Provider<ServiceLogoPaletteExtractor>((ref) {
  return LogoPaletteExtractor.extract;
});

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

String? serviceBrandingRedirectTarget(String serviceId, bool allowed) =>
    allowed ? null : '/session';

final logoPickerProvider = Provider<LogoPicker>(
  (ref) => FilePickerLogoPicker(),
);
