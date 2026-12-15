import '../entities/points_card.dart';

abstract interface class PointsCardsRepository {
  Future<List<PointsCardStudent>> getCardsData({
    required String serviceId,
    String? classId,
    List<String>? studentIds,
  });
}
