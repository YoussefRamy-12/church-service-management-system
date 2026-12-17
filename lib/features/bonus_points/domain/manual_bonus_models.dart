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
