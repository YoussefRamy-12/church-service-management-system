class ManualBonusException implements Exception {
  const ManualBonusException({
    this.code,
    this.backendMessage,
    this.unknownOutcome = false,
  });

  final String? code;
  final String? backendMessage;
  final bool unknownOutcome;

  @override
  String toString() => 'ManualBonusException($code, $backendMessage)';
}
