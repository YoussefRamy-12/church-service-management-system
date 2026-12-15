class PointsAnalyticsException implements Exception {
  const PointsAnalyticsException({this.code, this.backendMessage});

  final String? code;
  final String? backendMessage;

  @override
  String toString() => 'PointsAnalyticsException(code: $code)';
}
