import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../network/supabase_client_provider.dart';
import 'service_feature.dart';

final _serviceFeatureAuthUserProvider = StreamProvider<String?>((ref) async* {
  final client = ref.watch(supabaseClientProvider);
  yield client.auth.currentUser?.id;
  await for (final event in client.auth.onAuthStateChange) {
    yield event.session?.user.id;
  }
});

/// Loads service flags from Supabase, retaining a local snapshot for offline
/// use. If no snapshot has ever been loaded, ordinary modules fail open while
/// online-only/sensitive modules (points_store, pos, season_reset) fail closed.
final serviceFeaturesProvider =
    FutureProvider.family<ServiceFeatureSnapshot, String>((ref, serviceId) async {
  ref.watch(_serviceFeatureAuthUserProvider);
  final client = ref.watch(supabaseClientProvider);
  final database = ref.watch(appDatabaseProvider);
  final registry = ref.watch(serviceFeatureRegistryProvider);

  Map<String, bool> cached = const {};
  try {
    cached = await database.readCachedServiceFeatures(serviceId);
  } catch (_) {
    // A missing/corrupt local cache must not prevent the online refresh.
  }

  try {
    final response = await client
        .rpc(
          'get_service_features',
          params: {'p_service_id': serviceId},
        )
        .timeout(const Duration(seconds: 15));
    final remote = <String, bool>{};
    if (response is List) {
      for (final row in response.whereType<Map>()) {
        final key = row['feature_key'];
        final enabled = row['enabled'];
        if (key is String && enabled is bool) remote[key] = enabled;
      }
    }
    if (remote.isEmpty) {
      if (cached.isNotEmpty) {
        return ServiceFeatureSnapshot.withFallbacks(
          values: cached,
          registry: registry,
          fromCache: true,
        );
      }
      return ServiceFeatureSnapshot.offlineDefaults(registry);
    }
    try {
      await database.cacheServiceFeatures(serviceId, remote);
    } catch (_) {
      // Keep the fresh remote result usable if the optional cache write fails.
    }
    return ServiceFeatureSnapshot.withFallbacks(
      values: remote,
      registry: registry,
    );
  } catch (_) {
    if (cached.isNotEmpty) {
      return ServiceFeatureSnapshot.withFallbacks(
        values: cached,
        registry: registry,
        fromCache: true,
      );
    }
    return ServiceFeatureSnapshot.offlineDefaults(registry);
  }
});

Future<ServiceFeatureSnapshot> refreshServiceFeatures(
  WidgetRef ref,
  String serviceId,
) {
  ref.invalidate(serviceFeaturesProvider(serviceId));
  return ref.read(serviceFeaturesProvider(serviceId).future);
}

void invalidateServiceFeatures(Ref ref, String serviceId) {
  ref.invalidate(serviceFeaturesProvider(serviceId));
}
