import '../entities/points_store_operator.dart';

abstract interface class PointsStoreOperatorRepository {
  Future<List<PointsStoreOperator>> listOperators(String serviceId);

  Future<void> grant(String serviceId, String userId);

  Future<void> revoke(String serviceId, String userId);
}
