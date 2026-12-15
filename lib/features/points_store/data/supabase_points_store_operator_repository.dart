import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/points_store_operator.dart';
import '../domain/exceptions/points_store_operator_exception.dart';
import '../domain/repositories/points_store_operator_repository.dart';

class SupabasePointsStoreOperatorRepository
    implements PointsStoreOperatorRepository {
  const SupabasePointsStoreOperatorRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PointsStoreOperator>> listOperators(String serviceId) async {
    final servantRows = await _client
        .from('servant_profiles')
        .select('auth_user_id, name, role, account_status')
        .eq('service_id', serviceId)
        .eq('account_status', 'active')
        .order('name');

    final operatorRows = await _client
        .from('points_store_operators')
        .select('user_id, granted_at')
        .eq('service_id', serviceId)
        .isFilter('revoked_at', null);

    final grantsByUserId = <String, DateTime>{};
    for (final row in operatorRows) {
      final userId = row['user_id'] as String?;
      final grantedAt = row['granted_at'] as String?;
      if (userId == null || grantedAt == null) continue;
      grantsByUserId[userId] = DateTime.parse(grantedAt);
    }

    return servantRows
        .where((row) =>
            row['account_status'] == 'active' && row['auth_user_id'] != null)
        .map((row) {
          final userId = row['auth_user_id'] as String;
          return PointsStoreOperator(
            userId: userId,
            servantName: row['name'] as String? ?? '',
            role: row['role'] as String? ?? '',
            grantedAt: grantsByUserId[userId],
          );
        })
        .toList(growable: false);
  }

  @override
  Future<void> grant(String serviceId, String userId) async {
    try {
      await _client.rpc(
        'grant_points_store_operator',
        params: {
          'p_service_id': serviceId,
          'p_user_id': userId,
        },
      );
    } on PostgrestException catch (error) {
      throw PointsStoreOperatorException(
        code: error.code ?? '',
        backendMessage: error.message,
      );
    }
  }

  @override
  Future<void> revoke(String serviceId, String userId) async {
    try {
      await _client.rpc(
        'revoke_points_store_operator',
        params: {
          'p_service_id': serviceId,
          'p_user_id': userId,
        },
      );
    } on PostgrestException catch (error) {
      throw PointsStoreOperatorException(
        code: error.code ?? '',
        backendMessage: error.message,
      );
    }
  }
}
