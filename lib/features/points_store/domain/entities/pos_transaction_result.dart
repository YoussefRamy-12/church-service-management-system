class PosTransactionResult {
  const PosTransactionResult({
    required this.transactionId,
    required this.newBalance,
    required this.studentDisplayName,
    required this.createdAt,
  });

  final String transactionId;
  final int newBalance;
  final String studentDisplayName;
  final DateTime createdAt;
}
