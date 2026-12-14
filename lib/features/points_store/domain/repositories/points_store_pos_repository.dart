import '../entities/pos_student.dart';
import '../entities/pos_transaction.dart';
import '../entities/pos_transaction_result.dart';

abstract interface class PointsStorePosRepository {
  Future<bool> hasActiveOperator({
    required String serviceId,
    required String userId,
  });

  Future<PosStudent> lookupStudent({
    required String serviceId,
    required String studentId,
  });

  Future<PosTransactionResult> spendPoints({
    required String serviceId,
    required String studentId,
    required int amount,
    required String operationId,
    String? note,
  });

  Future<PosTransactionResult> undoSpend({
    required String serviceId,
    required String spendTransactionId,
    required String operationId,
  });

  Future<List<PosTransaction>> getMyTransactions({
    required String serviceId,
    int limit = 50,
  });
}
