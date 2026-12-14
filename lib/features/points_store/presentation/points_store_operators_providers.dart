import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../auth/auth.dart';
import '../data/supabase_points_store_operator_repository.dart';
import '../domain/entities/points_store_operator.dart';
import '../domain/repositories/points_store_operator_repository.dart';

final pointsStoreOperatorRepositoryProvider =
    Provider<PointsStoreOperatorRepository>((ref) {
  return SupabasePointsStoreOperatorRepository(
    ref.watch(supabaseClientProvider),
  );
});

final pointsStoreOperatorsProvider =
    FutureProvider.family<List<PointsStoreOperator>, String>((ref, serviceId) {
  return ref.watch(pointsStoreOperatorRepositoryProvider).listOperators(
        serviceId,
      );
});

final pointsStoreConnectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final pointsStoreOperatorsAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final identity = await ref.watch(currentSessionIdentityProvider.future);
    return switch (identity) {
      SuperAdminIdentity(:final profile) => profile.isActive,
      ServantIdentity(:final profile) =>
        _canManageOperators(profile, serviceId),
      MultiServiceServantIdentity(:final profiles) =>
        profiles.any((profile) => _canManageOperators(profile, serviceId)),
      _ => false,
    };
  },
);

bool _canManageOperators(ServantProfile profile, String serviceId) =>
    profile.serviceId == serviceId &&
    profile.isActive &&
    (profile.role == 'overall_leader' || profile.role == 'overall_helper');

String? pointsStoreOperatorsRedirectTarget(String serviceId, bool allowed) =>
    allowed ? null : '/session';
