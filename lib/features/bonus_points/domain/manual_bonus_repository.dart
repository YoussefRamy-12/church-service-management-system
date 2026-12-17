import 'manual_bonus_models.dart';

abstract interface class ManualBonusRepository {
  Future<ManualBonusAccess> getAccess(String serviceId);

  Future<List<ManualBonusStudent>> getStudents(String serviceId);

  Future<ManualBonusSettings> getSettings(String serviceId);

  Future<void> setSettings({
    required String serviceId,
    required List<String> bonusRoles,
    required int maxBonusPoints,
  });

  Future<ManualBonusAwardResult> award({
    required String serviceId,
    required String studentId,
    required int points,
    required String reason,
    required String operationId,
  });

  Future<ManualBonusAwardResult> reverse({
    required String serviceId,
    required String transactionId,
    required String operationId,
    required String reason,
  });

  Future<ManualBonusHistory> getHistory({
    required String serviceId,
    required String studentId,
    int limit = 50,
    int offset = 0,
  });
}
