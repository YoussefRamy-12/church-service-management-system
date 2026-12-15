class PosStudent {
  const PosStudent({
    required this.displayName,
    required this.className,
    required this.membershipStatus,
    required this.balance,
  });

  final String displayName;
  final String? className;
  final String membershipStatus;
  final int balance;

  bool get isActiveMember => membershipStatus == 'active';
}
