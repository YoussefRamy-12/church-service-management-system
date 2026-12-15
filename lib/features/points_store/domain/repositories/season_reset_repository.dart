import '../entities/season_reset_result.dart';

abstract interface class SeasonResetRepository {
  Future<SeasonResetResult> resetSeason({
    required String serviceId,
    required String password,
    required String confirmation,
  });
}
