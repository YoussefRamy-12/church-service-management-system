import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/season_reset_result.dart';
import '../domain/exceptions/points_season_reset_exception.dart';
import '../domain/repositories/season_reset_repository.dart';

class SupabaseSeasonResetRepository implements SeasonResetRepository {
  const SupabaseSeasonResetRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<SeasonResetResult> resetSeason({
    required String serviceId,
    required String password,
    required String confirmation,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'reset-points-season',
        body: {
          'service_id': serviceId,
          'password': password,
          'confirmation': confirmation,
        },
      );
      final data = response.data;
      if (response.status < 200 || response.status >= 300) {
        throw _exceptionFromPayload(data);
      }
      if (data is! Map) {
        throw const PointsSeasonResetUnexpectedException();
      }
      return SeasonResetResult(
        newSeasonId: data['new_season_id'] as String,
        studentsWithBalance: _asInt(data['students_with_balance']),
        pointsCleared: _asInt(data['points_cleared']),
      );
    } on FunctionException catch (error) {
      throw _exceptionFromPayload(error.details, status: error.status);
    } on PointsSeasonResetException {
      rethrow;
    } catch (_) {
      throw const PointsSeasonResetUnexpectedException();
    }
  }

  PointsSeasonResetException _exceptionFromPayload(
    Object? payload, {
    int? status,
  }) {
    Object? decoded = payload;
    if (payload is String) {
      try {
        decoded = jsonDecode(payload);
      } catch (_) {
        decoded = null;
      }
    }
    final map = decoded is Map ? decoded : const <Object?, Object?>{};
    final code = map['error']?.toString();
    if (code == null && status == 401) {
      return const PointsSeasonResetNotSignedInException();
    }
    if (code == null && status == 403) {
      return const PointsSeasonResetUnauthorizedException();
    }
    if (code == null && status == 429) {
      return const PointsSeasonResetTooManyAttemptsException();
    }
    if (code == null && status == 409) {
      return const PointsSeasonResetNoOpenSeasonException();
    }
    return switch (code) {
      'PASSWORD_VERIFICATION_FAILED' =>
        const PointsSeasonResetWrongPasswordException(),
      'TOO_MANY_ATTEMPTS' => const PointsSeasonResetTooManyAttemptsException(),
      'NOT_AUTHORIZED' => const PointsSeasonResetUnauthorizedException(),
      'SERVICE_NAME_MISMATCH' => const PointsSeasonResetNameMismatchException(),
      'NOT_SIGNED_IN' => const PointsSeasonResetNotSignedInException(),
      'NO_OPEN_SEASON' => const PointsSeasonResetNoOpenSeasonException(),
      _ => const PointsSeasonResetUnexpectedException(),
    };
  }

  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
