import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/manual_bonus_exception.dart';
import '../domain/manual_bonus_models.dart';
import '../domain/manual_bonus_repository.dart';

class SupabaseManualBonusRepository implements ManualBonusRepository {
  const SupabaseManualBonusRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ManualBonusSettings> getSettings(String serviceId) async {
    try {
      final response = await _client.rpc(
        'get_bonus_points_settings',
        params: {'p_service_id': serviceId},
      );
      final rows = response as List<dynamic>;
      if (rows.isEmpty) {
        throw const ManualBonusException(
          code: 'P0002',
          backendMessage: 'bonus_points_settings_not_found',
        );
      }
      return ManualBonusSettings.fromMap(
        Map<String, dynamic>.from(rows.first as Map),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } on ManualBonusException {
      rethrow;
    } catch (_) {
      throw const ManualBonusException(unknownOutcome: true);
    }
  }

  @override
  Future<void> setSettings({
    required String serviceId,
    required List<String> bonusRoles,
    required int maxBonusPoints,
  }) async {
    try {
      await _client.rpc(
        'set_bonus_points_settings',
        params: {
          'p_service_id': serviceId,
          'p_bonus_roles': bonusRoles,
          'p_max_bonus_points': maxBonusPoints,
        },
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const ManualBonusException(unknownOutcome: true);
    }
  }

  @override
  Future<ManualBonusAwardResult> award({
    required String serviceId,
    required String studentId,
    required int points,
    required String reason,
    required String operationId,
  }) async {
    try {
      final response = await _client.rpc(
        'award_manual_bonus',
        params: {
          'p_service_id': serviceId,
          'p_student_id': studentId,
          'p_points': points,
          'p_reason': reason,
          'p_operation_id': operationId,
        },
      );
      return ManualBonusAwardResult.fromMap(
        Map<String, dynamic>.from(response as Map),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const ManualBonusException(unknownOutcome: true);
    }
  }

  @override
  Future<ManualBonusAwardResult> reverse({
    required String serviceId,
    required String transactionId,
    required String operationId,
    required String reason,
  }) async {
    try {
      final response = await _client.rpc(
        'reverse_manual_bonus',
        params: {
          'p_service_id': serviceId,
          'p_transaction_id': transactionId,
          'p_operation_id': operationId,
          'p_reason': reason,
        },
      );
      return ManualBonusAwardResult.fromMap(
        Map<String, dynamic>.from(response as Map),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const ManualBonusException(unknownOutcome: true);
    }
  }

  @override
  Future<ManualBonusHistory> getHistory({
    required String serviceId,
    required String studentId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final response = await _client.rpc(
        'get_manual_bonus_history',
        params: {
          'p_service_id': serviceId,
          'p_student_id': studentId,
          'p_limit': limit.clamp(1, 100),
          'p_offset': offset < 0 ? 0 : offset,
        },
      );
      return ManualBonusHistory.fromMap(
        Map<String, dynamic>.from(response as Map),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const ManualBonusException(unknownOutcome: true);
    }
  }

  ManualBonusException _serverFailure(PostgrestException error) =>
      ManualBonusException(
        code: error.code,
        backendMessage: error.message,
      );
}
