class PointsStoreOperatorException implements Exception {
  const PointsStoreOperatorException({
    required this.code,
    required this.backendMessage,
  });

  final String code;
  final String backendMessage;

  @override
  String toString() => 'PointsStoreOperatorException($code)';
}
