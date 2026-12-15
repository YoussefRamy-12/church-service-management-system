import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/points_analytics.dart';
import '../domain/exceptions/points_analytics_exception.dart';
import '../domain/repositories/points_analytics_repository.dart';

class SupabasePointsAnalyticsRepository implements PointsAnalyticsRepository {
  const SupabasePointsAnalyticsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PointsAnalyticsSeason>> getSeasons({
    required String serviceId,
  }) async {
    try {
      final response = await _client.rpc(
        'get_points_seasons',
        params: {'p_service_id': serviceId},
      );
      return (response as List<dynamic>)
          .map((item) {
            final row = Map<String, dynamic>.from(item as Map);
            return PointsAnalyticsSeason(
              id: row['id'] as String,
              startedAt: DateTime.parse(row['started_at'] as String).toLocal(),
              endedAt: row['ended_at'] == null
                  ? null
                  : DateTime.parse(row['ended_at'] as String).toLocal(),
              isCurrent: row['is_current'] as bool? ?? false,
            );
          })
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsAnalyticsException();
    }
  }

  @override
  Future<PointsAnalyticsResult> getAnalytics({
    required String serviceId,
    required PointsAnalyticsMetric metric,
    String? seasonId,
    bool allSeasons = false,
  }) async {
    try {
      final response = await _client.rpc(
        'get_points_analytics',
        params: {
          'p_service_id': serviceId,
          'p_metric': metric.rpcValue,
          'p_season_id': seasonId,
          'p_all_seasons': allSeasons,
        },
      );
      final row = Map<String, dynamic>.from(response as Map);
      final scope = Map<String, dynamic>.from(row['scope'] as Map);
      final summary = Map<String, dynamic>.from(row['summary'] as Map);
      final histogram = Map<String, dynamic>.from(row['histogram'] as Map);
      return PointsAnalyticsResult(
        seasonId: scope['season_id'] as String?,
        startedAt: _date(scope['started_at']),
        endedAt: _date(scope['ended_at']),
        metric: PointsAnalyticsMetric.values.firstWhere(
          (value) => value.rpcValue == scope['metric'],
          orElse: () => metric,
        ),
        allSeasons: scope['all_seasons'] as bool? ?? allSeasons,
        summary: PointsAnalyticsSummary(
          membersCount: _asInt(summary['members_count']),
          positiveBalanceMembersCount: _asInt(summary['positive_balance_members_count']),
          total: _asNum(summary['total']),
          mean: _asNum(summary['mean']),
          median: _asNum(summary['median']),
          min: _asNum(summary['min']),
          max: _asNum(summary['max']),
          range: _asNum(summary['range']),
          q1: _asNum(summary['q1']),
          q3: _asNum(summary['q3']),
          stddev: _asNum(summary['stddev']),
        ),
        buckets: ((histogram['buckets'] as List<dynamic>? ?? const []))
            .map((item) {
              final bucket = Map<String, dynamic>.from(item as Map);
              return PointsAnalyticsBucket(
                from: _asNum(bucket['from']),
                to: _asNum(bucket['to']),
                count: _asInt(bucket['count']),
              );
            })
            .toList(growable: false),
        weeklySeries: ((row['weekly_series'] as List<dynamic>? ?? const []))
            .map((item) {
              final week = Map<String, dynamic>.from(item as Map);
              return PointsAnalyticsWeek(
                weekStart: DateTime.parse(week['week_start'] as String),
                earned: _asNum(week['earned']),
                spent: _asNum(week['spent']),
              );
            })
            .toList(growable: false),
        topStudents: ((row['top_students'] as List<dynamic>? ?? const []))
            .map((item) {
              final student = Map<String, dynamic>.from(item as Map);
              return PointsAnalyticsTopStudent(
                displayName: student['display_name'] as String? ?? '',
                className: student['class_name'] as String?,
                value: _asNum(student['value']),
              );
            })
            .toList(growable: false),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsAnalyticsException();
    }
  }

  PointsAnalyticsException _serverFailure(PostgrestException error) =>
      PointsAnalyticsException(
        code: error.code,
        backendMessage: error.message,
      );

  DateTime? _date(dynamic value) =>
      value == null ? null : DateTime.parse(value as String).toLocal();

  num _asNum(dynamic value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
