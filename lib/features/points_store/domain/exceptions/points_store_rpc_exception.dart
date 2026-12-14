class PointsStoreRpcException implements Exception {
  const PointsStoreRpcException({
    this.code,
    this.backendMessage,
    this.unknownOutcome = false,
  });

  final String? code;
  final String? backendMessage;

  /// True when the request failed without a server response and may have
  /// committed. The caller must retry with the same operation UUID.
  final bool unknownOutcome;

  @override
  String toString() => 'PointsStoreRpcException(unknownOutcome: $unknownOutcome)';
}
