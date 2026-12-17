import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Streams cached flags immediately, then refreshes them from Supabase.
/// With no cache ever loaded and no successful network read, attendance,
/// follow_up, reports, weekly_prep, spiritual_notebook, export, and graduation
/// fail open to preserve offline workflows. The online-only points_store, pos,
/// season_reset, and bonus_points modules are marked sensitive and fail closed.
final serviceFeaturesProvider =
    StreamProvider.family<ServiceFeatureSnapshot, String>((ref, serviceId) async* {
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

  if (cached.isNotEmpty) {
    yield ServiceFeatureSnapshot.withFallbacks(
      values: cached,
      registry: registry,
      fromCache: true,
    );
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
      for (final row in response.whereType<Map<String, dynamic>>()) {
        final key = row['feature_key'];
        final enabled = row['enabled'];
        if (key is String && enabled is bool) remote[key] = enabled;
      }
    }

    if (response is List) {
      final snapshot = ServiceFeatureSnapshot.withFallbacks(
        values: remote,
        registry: registry,
      );
      try {
        // Persist all server keys plus explicit false values for registered
        // keys omitted by the server, so offline reads stay fail-closed while
        // unknown future keys remain available to newer app versions.
        await database.cacheServiceFeatures(serviceId, {
          ...remote,
          ...snapshot.values,
        });
      } catch (_) {
        // Keep the fresh remote result usable if the optional cache write fails.
      }
      yield snapshot;
    } else if (cached.isEmpty) {
      yield ServiceFeatureSnapshot.offlineDefaults(registry);
    }
  } catch (_) {
    if (cached.isEmpty) {
      yield ServiceFeatureSnapshot.offlineDefaults(registry);
    }
  }
});

/// Forces a server read after a Super Admin edit, persists it, then invalidates
/// the stream so every active consumer observes the refreshed snapshot.
Future<ServiceFeatureSnapshot> refreshServiceFeatures(
  WidgetRef ref,
  String serviceId,
) async {
  final client = ref.read(supabaseClientProvider);
  final database = ref.read(appDatabaseProvider);
  final registry = ref.read(serviceFeatureRegistryProvider);
  final response = await client
      .rpc(
        'get_service_features',
        params: {'p_service_id': serviceId},
      )
      .timeout(const Duration(seconds: 15));
  final remote = <String, bool>{};
  if (response is List) {
    for (final row in response.whereType<Map<String, dynamic>>()) {
      final key = row['feature_key'];
      final enabled = row['enabled'];
      if (key is String && enabled is bool) remote[key] = enabled;
    }
  }
  if (response is! List) {
    throw StateError('تعذر تحديث إعدادات وحدات الخدمة.');
  }
  final snapshot = ServiceFeatureSnapshot.withFallbacks(
    values: remote,
    registry: registry,
  );
  try {
    await database.cacheServiceFeatures(serviceId, {
      ...remote,
      ...snapshot.values,
    });
  } catch (_) {
    // The server update is authoritative; a local cache failure is non-fatal.
  }
  ref.invalidate(serviceFeaturesProvider(serviceId));
  return snapshot;
}

void invalidateServiceFeatures(Ref ref, String serviceId) {
  ref.invalidate(serviceFeaturesProvider(serviceId));
}
