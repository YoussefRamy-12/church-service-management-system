import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/supabase_client_provider.dart';
import '../../auth/auth.dart';
import '../../service/service.dart';
import '../data/supabase_season_reset_repository.dart';
import '../domain/entities/points_analytics.dart';
import '../domain/exceptions/points_season_reset_exception.dart';
import '../domain/repositories/season_reset_repository.dart';
import 'points_analytics_providers.dart';

final seasonResetRepositoryProvider = Provider<SeasonResetRepository>((ref) {
  return SupabaseSeasonResetRepository(ref.watch(supabaseClientProvider));
});

final pointsSeasonResetAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final identity = await ref.watch(currentSessionIdentityProvider.future);
    return pointsSeasonResetCanAccess(identity, serviceId);
  },
);

bool pointsSeasonResetCanAccess(SessionIdentity? identity, String serviceId) {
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

String? pointsSeasonResetRedirectTarget(bool allowed) =>
    allowed ? null : '/session';

final pointsSeasonResetServiceNameProvider =
    FutureProvider.family<String, String>((ref, serviceId) async {
  final service = await ref.watch(serviceRepositoryProvider).getService(serviceId);
  if (service == null || service.name.trim().isEmpty) {
    throw const PointsSeasonResetUnexpectedException();
  }
  return service.name;
});

final pointsAnalyticsSeasonsProvider =
    FutureProvider.family<List<PointsAnalyticsSeason>, String>(
  (ref, serviceId) => ref.watch(pointsAnalyticsRepositoryProvider).getSeasons(
        serviceId: serviceId,
      ),
);

final pointsAnalyticsCurrentBalanceProvider =
    FutureProvider.family<PointsAnalyticsResult, String>(
  (ref, serviceId) => ref.watch(pointsAnalyticsRepositoryProvider).getAnalytics(
        serviceId: serviceId,
        metric: PointsAnalyticsMetric.balance,
      ),
);
