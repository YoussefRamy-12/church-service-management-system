class PosTransaction {
  const PosTransaction({
    required this.transactionId,
    required this.transactionType,
    required this.points,
    required this.studentDisplayName,
    required this.note,
    required this.createdAt,
  });

  final String transactionId;
  final String transactionType;
  final int points;
  final String studentDisplayName;
  final String? note;
  final DateTime createdAt;

  bool get isSpend => transactionType == 'spend';
  bool get isRefund => transactionType == 'refund';
}
