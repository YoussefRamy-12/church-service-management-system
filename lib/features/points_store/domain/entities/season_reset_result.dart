import 'package:flutter/foundation.dart';

@immutable
class SeasonResetResult {
  const SeasonResetResult({
    required this.newSeasonId,
    required this.studentsWithBalance,
    required this.pointsCleared,
  });

  final String newSeasonId;
  final int studentsWithBalance;
  final int pointsCleared;
}
