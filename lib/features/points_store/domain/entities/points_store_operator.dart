class PointsStoreOperator {
  const PointsStoreOperator({
    required this.userId,
    required this.servantName,
    required this.role,
    this.grantedAt,
  });

  final String userId;
  final String servantName;
  final String role;

  /// Null means the servant does not currently have the additional POS grant.
  final DateTime? grantedAt;

  bool get hasPermission => grantedAt != null;
}
