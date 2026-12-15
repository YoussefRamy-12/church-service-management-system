import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/points_card.dart';
import '../domain/exceptions/points_cards_exception.dart';
import '../domain/repositories/points_cards_repository.dart';

class SupabasePointsCardsRepository implements PointsCardsRepository {
  const SupabasePointsCardsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PointsCardStudent>> getCardsData({
    required String serviceId,
    String? classId,
    List<String>? studentIds,
  }) async {
    try {
      final response = await _client.rpc(
        'get_points_cards_data',
        params: {
          'p_service_id': serviceId,
          'p_class_id': classId,
          'p_student_ids': studentIds,
        },
      );
      return (response as List<dynamic>)
          .map((item) {
            final row = Map<String, dynamic>.from(item as Map);
            return PointsCardStudent(
              studentId: row['student_id'] as String,
              displayName: row['display_name'] as String? ?? '',
              className: row['class_name'] as String?,
              balance: _asInt(row['balance']),
              earnedTotal: _asInt(row['earned_total']),
              asOf: DateTime.parse(row['as_of'] as String).toLocal(),
              asOfDateCairo: row['as_of_date_cairo'] as String,
            );
          })
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw PointsCardsException(
        code: error.code,
        backendMessage: error.message,
      );
    } catch (_) {
      throw const PointsCardsException();
    }
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
