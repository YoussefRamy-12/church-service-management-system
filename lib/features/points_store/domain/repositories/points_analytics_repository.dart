import '../entities/points_analytics.dart';

abstract interface class PointsAnalyticsRepository {
  Future<List<PointsAnalyticsSeason>> getSeasons({
    required String serviceId,
  });

  Future<PointsAnalyticsResult> getAnalytics({
    required String serviceId,
    required PointsAnalyticsMetric metric,
    String? seasonId,
    bool allSeasons = false,
  });
}
