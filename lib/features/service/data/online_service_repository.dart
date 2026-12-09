import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../domain/entities/service.dart';
import '../domain/entities/service_class.dart';
import '../domain/entities/stage.dart';
import '../domain/exceptions/service_branding_exception.dart';
import '../domain/repositories/service_repository.dart';
import 'supabase_service_repository.dart';

/// Online-only implementation of [ServiceRepository].
///
/// Dispatches directly to Supabase without local Drift caching or sync queues.
class OnlineServiceRepository implements ServiceRepository {
  OnlineServiceRepository({
    required SupabaseServiceRepository remote,
    required SupabaseClient client,
    ConnectivityService? connectivity,
  }) : _remote = remote,
       _client = client,
       _connectivity = connectivity ?? ConnectivityServiceImpl();

  final SupabaseServiceRepository _remote;
  final SupabaseClient _client;
  final ConnectivityService _connectivity;

  Future<void> _requireOnline() async {
    if (!await _connectivity.isOnline) {
      throw const ServiceBrandingOfflineException();
    }
  }

  Future<T> _runOnline<T>(Future<T> Function() operation) async {
    await _requireOnline();
    try {
      return await operation();
    } catch (_) {
      if (!await _connectivity.isOnline) {
        throw const ServiceBrandingOfflineException();
      }
      rethrow;
    }
  }

  @override
  Future<Service?> getService(String serviceId) => _remote.getService(serviceId);

  @override
  Stream<List<Stage>> watchStages(String serviceId) =>
      _remote.watchStages(serviceId);

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) =>
      _remote.watchClasses(stageId);

  @override
  Future<List<Stage>> getStages(String serviceId) =>
      _remote.fetchStages(serviceId);

  @override
  Future<List<ServiceClass>> getClasses(String stageId) =>
      _remote.fetchClasses(stageId);

  @override
  Future<void> deleteStage(String id) async {
    final rows = await _client.from('stages').delete().eq('id', id).select('id');
    if (rows.isEmpty) {
      throw StateError('Stage deletion was rejected by server or not found.');
    }
  }

  @override
  Future<void> deleteClass(String id) async {
    final rows = await _client.from('classes').delete().eq('id', id).select('id');
    if (rows.isEmpty) {
      throw StateError('Class deletion was rejected by server or not found.');
    }
  }

  @override
  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) => _remote.updateMeetingStartTime(
    serviceId: serviceId,
    meetingStartTime: meetingStartTime,
  );

  @override
  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) => _remote.updateMeetingSchedule(
    serviceId: serviceId,
    meetingStartTime: meetingStartTime,
    meetingFrequency: meetingFrequency,
    meetingWeekday: meetingWeekday,
    meetingMonthDay: meetingMonthDay,
    earlyAttendanceMinutes: earlyAttendanceMinutes,
  );

  @override
  Future<void> updateBranding({
    required String serviceId,
    required String? nameEn,
    required String? description,
    required String? primaryColor,
    required String? secondaryColor,
    required String? accentColor,
    required PaletteSource paletteSource,
    bool updatePalette = true,
  }) async {
    await _runOnline(
      () => _remote.updateBranding(
        serviceId: serviceId,
        nameEn: nameEn,
        description: description,
        primaryColor: primaryColor,
        secondaryColor: secondaryColor,
        accentColor: accentColor,
        paletteSource: paletteSource,
        updatePalette: updatePalette,
      ),
    );
  }

  @override
  Future<String> uploadLogo(
    String serviceId,
    Uint8List bytes,
    String mimeType,
  ) async {
    return _runOnline(() => _remote.uploadLogo(serviceId, bytes, mimeType));
  }

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async {
    return _runOnline(() => _remote.downloadLogoBytes(logoPath));
  }

  @override
  Future<void> removeLogo(String serviceId) async {
    await _runOnline(() => _remote.removeLogo(serviceId));
  }

  @override
  Future<void> refreshStages(String serviceId) =>
      _remote.fetchStages(serviceId);

  @override
  Future<void> refreshClasses(String stageId) =>
      _remote.fetchClasses(stageId);

  @override
  Future<void> refreshReportingPeriods(String serviceId) =>
      _remote.fetchReportingPeriods(serviceId);

  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(
    String serviceId,
  ) async {
    final rows = await _remote.fetchReportingPeriods(serviceId);
    return rows
        .map(
          (row) => CachedReportingPeriod(
            id: row['id'] as String,
            serviceId: row['service_id'] as String,
            name: row['name'] as String,
            type: row['type'] as String,
            startDate: row['start_date'] as String,
            endDate: row['end_date'] as String,
            cachedAt: DateTime.now(),
          ),
        )
        .toList();
  }

  @override
  Future<void> addReportingPeriod({
    required String serviceId,
    required String name,
    required String type,
    required String startDate,
    required String endDate,
  }) async {
    final id = const Uuid().v4();
    await _client.from('reporting_periods').insert({
      'id': id,
      'service_id': serviceId,
      'name': name,
      'type': type,
      'start_date': startDate,
      'end_date': endDate,
    });
  }
}
