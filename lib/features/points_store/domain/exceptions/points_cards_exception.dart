class PointsCardsException implements Exception {
  const PointsCardsException({this.code, this.backendMessage});

  final String? code;
  final String? backendMessage;

  @override
  String toString() => 'PointsCardsException(code: $code)';
}
