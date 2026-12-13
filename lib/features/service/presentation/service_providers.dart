import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/logo_palette_extractor.dart';
import '../../../app/providers/service_branding_providers.dart';
import '../domain/entities/service.dart';
import 'logo_picker.dart';
import '../../auth/domain/entities/session_identity.dart';
import '../../auth/domain/entities/servant_profile.dart';
import '../../auth/presentation/auth_providers.dart';

export '../../../app/providers/service_branding_providers.dart';

typedef ServiceLogoPaletteExtractor = Future<List<ServicePaletteSuggestion>>
    Function(Uint8List bytes);

final serviceLogoPaletteExtractorProvider =
    Provider<ServiceLogoPaletteExtractor>((ref) {
  return LogoPaletteExtractor.extract;
});

/// Loads and read-through caches the service addressed by the route.
/// The local cache remains available for view-only offline use.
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
