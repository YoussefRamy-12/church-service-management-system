import 'package:flutter/foundation.dart';

enum PointsAnalyticsMetric {
  earned('earned', 'المكتسب'),
  balance('balance', 'الرصيد الحالي'),
  spent('spent', 'المصروف');

  const PointsAnalyticsMetric(this.rpcValue, this.label);
  final String rpcValue;
  final String label;
}

@immutable
class PointsAnalyticsSeason {
  const PointsAnalyticsSeason({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.isCurrent,
  });

  final String id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final bool isCurrent;
}

@immutable
class PointsAnalyticsSummary {
  const PointsAnalyticsSummary({
    required this.membersCount,
    this.positiveBalanceMembersCount = 0,
    required this.total,
    required this.mean,
    required this.median,
    required this.min,
    required this.max,
    required this.range,
    required this.q1,
    required this.q3,
    required this.stddev,
  });

  final int membersCount;
  final int positiveBalanceMembersCount;
  final num total;
  final num mean;
  final num median;
  final num min;
  final num max;
  final num range;
  final num q1;
  final num q3;
  final num stddev;
}

@immutable
class PointsAnalyticsBucket {
  const PointsAnalyticsBucket({
    required this.from,
    required this.to,
    required this.count,
  });

  final num from;
  final num to;
  final int count;
}

@immutable
class PointsAnalyticsWeek {
  const PointsAnalyticsWeek({
    required this.weekStart,
    required this.earned,
    required this.spent,
  });

  final DateTime weekStart;
  final num earned;
  final num spent;
}

@immutable
class PointsAnalyticsTopStudent {
  const PointsAnalyticsTopStudent({
    required this.displayName,
    required this.className,
    required this.value,
  });

  final String displayName;
  final String? className;
  final num value;
}

@immutable
class PointsAnalyticsResult {
  const PointsAnalyticsResult({
    required this.seasonId,
    required this.startedAt,
    required this.endedAt,
    required this.metric,
    required this.allSeasons,
    required this.summary,
    required this.buckets,
    required this.weeklySeries,
    required this.topStudents,
  });

  final String? seasonId;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final PointsAnalyticsMetric metric;
  final bool allSeasons;
  final PointsAnalyticsSummary summary;
  final List<PointsAnalyticsBucket> buckets;
  final List<PointsAnalyticsWeek> weeklySeries;
  final List<PointsAnalyticsTopStudent> topStudents;

  bool get hasMembers => summary.membersCount > 0;
  bool get hasMetricPoints => summary.min != 0 || summary.max != 0;
}
