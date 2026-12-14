import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../auth/auth.dart';
import '../data/supabase_points_analytics_repository.dart';
import '../domain/entities/points_analytics.dart';
import '../domain/repositories/points_analytics_repository.dart';

final pointsAnalyticsRepositoryProvider =
    Provider<PointsAnalyticsRepository>((ref) {
  return SupabasePointsAnalyticsRepository(
    ref.watch(supabaseClientProvider),
  );
});

final pointsAnalyticsConnectivityProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final pointsStoreAnalyticsAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final identity = await ref.watch(currentSessionIdentityProvider.future);
    return pointsStoreAnalyticsCanAccess(identity, serviceId);
  },
);

bool pointsStoreAnalyticsCanAccess(
  SessionIdentity? identity,
  String serviceId,
) {
  bool profileAllowed(ServantProfile profile) =>
      profile.isActive &&
      profile.serviceId == serviceId &&
      (profile.role == 'overall_leader' || profile.role == 'overall_helper');

  return switch (identity) {
    SuperAdminIdentity(:final profile) => profile.isActive,
    ServantIdentity(:final profile) => profileAllowed(profile),
    MultiServiceServantIdentity(:final profiles) =>
      profiles.any(profileAllowed),
    _ => false,
  };
}

String? pointsStoreAnalyticsRedirectTarget(bool allowed) =>
    allowed ? null : '/session';
