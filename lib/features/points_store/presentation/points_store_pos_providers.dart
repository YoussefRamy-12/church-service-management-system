import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../auth/auth.dart';
import '../data/supabase_points_store_pos_repository.dart';
import '../domain/repositories/points_store_pos_repository.dart';

final pointsStorePosRepositoryProvider =
    Provider<PointsStorePosRepository>((ref) {
  return SupabasePointsStorePosRepository(
    ref.watch(supabaseClientProvider),
  );
});

final pointsStorePosConnectivityProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final pointsStorePosAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final identity = await ref.watch(currentSessionIdentityProvider.future);
    final repository = ref.watch(pointsStorePosRepositoryProvider);

    bool canUseProfile(ServantProfile profile) {
      if (!profile.isActive || profile.serviceId != serviceId) return false;
      if (profile.role == 'overall_leader' ||
          profile.role == 'overall_helper') {
        return true;
      }
      return repository.hasActiveOperator(
        serviceId: serviceId,
        userId: profile.authUserId,
      );
    }

    return switch (identity) {
      SuperAdminIdentity(:final profile) => profile.isActive,
      ServantIdentity(:final profile) => await canUseProfile(profile),
      MultiServiceServantIdentity(:final profiles) => await _anyAllowed(
          profiles,
          canUseProfile,
        ),
      _ => false,
    };
  },
);

Future<bool> _anyAllowed(
  List<ServantProfile> profiles,
  Future<bool> Function(ServantProfile) predicate,
) async {
  for (final profile in profiles) {
    if (await predicate(profile)) return true;
  }
  return false;
}

String? pointsStorePosRedirectTarget(bool allowed) =>
    allowed ? null : '/session';
