class ManualBonusSettings {
  const ManualBonusSettings({
    required this.bonusRoles,
    required this.maxBonusPoints,
  });

  final List<String> bonusRoles;
  final int maxBonusPoints;

  factory ManualBonusSettings.fromMap(Map<String, dynamic> map) {
    return ManualBonusSettings(
      bonusRoles: (map['bonus_roles'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      maxBonusPoints: _asInt(map['max_bonus_points']),
    );
  }
}

class ManualBonusAwardResult {
  const ManualBonusAwardResult({
    required this.transactionId,
    required this.newTotal,
    required this.studentDisplayName,
    required this.createdAt,
  });

  final String transactionId;
  final int newTotal;
  final String studentDisplayName;
  final DateTime createdAt;

  factory ManualBonusAwardResult.fromMap(Map<String, dynamic> map) {
    return ManualBonusAwardResult(
      transactionId: map['transaction_id'] as String,
      newTotal: _asInt(map['new_total']),
      studentDisplayName: map['student_display_name'] as String? ?? '',
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    );
  }
}

class ManualBonusHistoryEntry {
  const ManualBonusHistoryEntry({
    required this.transactionId,
    required this.points,
    required this.reason,
    required this.awarderName,
    required this.createdAt,
    required this.isReversed,
  });

  final String transactionId;
  final int points;
  final String reason;
  final String awarderName;
  final DateTime createdAt;
  final bool isReversed;

  factory ManualBonusHistoryEntry.fromMap(Map<String, dynamic> map) {
    return ManualBonusHistoryEntry(
      transactionId: map['transaction_id'] as String,
      points: _asInt(map['points']),
      reason: map['reason'] as String? ?? '',
      awarderName: map['awarder_name'] as String? ?? '',
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      isReversed: map['is_reversed'] as bool? ?? false,
    );
  }
}

class ManualBonusHistory {
  const ManualBonusHistory({
    required this.transactions,
    required this.currentTotal,
  });

  final List<ManualBonusHistoryEntry> transactions;
  final int currentTotal;

  factory ManualBonusHistory.fromMap(Map<String, dynamic> map) {
    final rows = map['transactions'] as List<dynamic>? ?? const [];
    return ManualBonusHistory(
      transactions: rows
          .whereType<Map>()
          .map((row) => ManualBonusHistoryEntry.fromMap(
                Map<String, dynamic>.from(row),
              ))
          .toList(growable: false),
      currentTotal: _asInt(map['current_total']),
    );
  }
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

class ManualBonusStudent {
  const ManualBonusStudent({
    required this.id,
    required this.name,
    required this.membershipStatus,
    this.grade,
  });

  final String id;
  final String name;
  final String membershipStatus;
  final String? grade;

  factory ManualBonusStudent.fromDirectoryRow(Map<String, dynamic> row) {
    return ManualBonusStudent(
      id: row['student_id'] as String,
      name: row['student_name'] as String? ?? '',
      membershipStatus: row['membership_status'] as String? ?? '',
      grade: row['grade'] as String?,
    );
  }
}

class ManualBonusAccess {
  const ManualBonusAccess({
    this.role,
    this.isSuperAdmin = false,
    this.isAllowedRole = false,
    this.moduleEnabled = true,
  });

  static const denied = ManualBonusAccess();
  static const disabled = ManualBonusAccess(moduleEnabled: false);

  final String? role;
  final bool isSuperAdmin;
  final bool isAllowedRole;
  final bool moduleEnabled;

  bool get canManage =>
      isSuperAdmin || role == 'overall_leader' || role == 'overall_helper';

  bool get canOpen =>
      moduleEnabled && (isSuperAdmin || canManage || isAllowedRole);

  bool get canReverse => moduleEnabled && canManage;

  bool canAward(List<String> allowedRoles) =>
      moduleEnabled && (isSuperAdmin || (role != null && allowedRoles.contains(role)));
}
