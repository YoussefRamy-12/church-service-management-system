import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/pos_student.dart';
import '../domain/entities/pos_transaction.dart';
import '../domain/entities/pos_transaction_result.dart';
import '../domain/exceptions/points_store_rpc_exception.dart';
import '../domain/repositories/points_store_pos_repository.dart';

class SupabasePointsStorePosRepository implements PointsStorePosRepository {
  const SupabasePointsStorePosRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> hasActiveOperator({
    required String serviceId,
    required String userId,
  }) async {
    try {
      final row = await _client
          .from('points_store_operators')
          .select('id')
          .eq('service_id', serviceId)
          .eq('user_id', userId)
          .isFilter('revoked_at', null)
          .maybeSingle();
      return row != null;
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsStoreRpcException();
    }
  }

  @override
  Future<PosStudent> lookupStudent({
    required String serviceId,
    required String studentId,
  }) async {
    try {
      final response = await _client.rpc(
        'pos_lookup_student',
        params: {
          'p_service_id': serviceId,
          'p_student_id': studentId,
        },
      );
      final row = Map<String, dynamic>.from(response as Map);
      return PosStudent(
        displayName: row['display_name'] as String? ?? '',
        className: row['class_name'] as String?,
        membershipStatus: row['membership_status'] as String? ?? '',
        balance: _asInt(row['balance']),
      );
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsStoreRpcException();
    }
  }

  @override
  Future<PosTransactionResult> spendPoints({
    required String serviceId,
    required String studentId,
    required int amount,
    required String operationId,
    String? note,
  }) async {
    try {
      final response = await _client.rpc(
        'pos_spend_points',
        params: {
          'p_service_id': serviceId,
          'p_student_id': studentId,
          'p_amount': amount,
          'p_operation_id': operationId,
          'p_note': note,
        },
      );
      return _transactionResult(response);
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsStoreRpcException(unknownOutcome: true);
    }
  }

  @override
  Future<PosTransactionResult> undoSpend({
    required String serviceId,
    required String spendTransactionId,
    required String operationId,
  }) async {
    try {
      final response = await _client.rpc(
        'pos_undo_spend',
        params: {
          'p_service_id': serviceId,
          'p_spend_transaction_id': spendTransactionId,
          'p_operation_id': operationId,
        },
      );
      return _transactionResult(response);
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsStoreRpcException(unknownOutcome: true);
    }
  }

  @override
  Future<List<PosTransaction>> getMyTransactions({
    required String serviceId,
    int limit = 50,
  }) async {
    try {
      final response = await _client.rpc(
        'get_my_pos_transactions',
        params: {
          'p_service_id': serviceId,
          'p_limit': limit.clamp(1, 50),
        },
      );
      return (response as List<dynamic>)
          .map((item) {
            final row = Map<String, dynamic>.from(item as Map);
            return PosTransaction(
              transactionId: row['transaction_id'] as String,
              transactionType: row['transaction_type'] as String,
              points: _asInt(row['points']),
              studentDisplayName:
                  row['student_display_name'] as String? ?? '',
              note: row['note'] as String?,
              createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
              sourceId: row['source_id'] as String?,
              isRefunded: row['is_refunded'] as bool? ?? false,
            );
          })
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw _serverFailure(error);
    } catch (_) {
      throw const PointsStoreRpcException();
    }
  }

  PointsStoreRpcException _serverFailure(PostgrestException error) =>
      PointsStoreRpcException(
        code: error.code,
        backendMessage: error.message,
      );

  PosTransactionResult _transactionResult(dynamic response) {
    final row = Map<String, dynamic>.from(response as Map);
    return PosTransactionResult(
      transactionId: row['transaction_id'] as String,
      newBalance: _asInt(row['new_balance']),
      studentDisplayName: row['student_display_name'] as String? ?? '',
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
