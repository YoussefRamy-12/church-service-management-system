import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/sync/sync_operation.dart';
import '../../../core/sync/sync_queue_repository.dart';
import '../domain/entities/service.dart';
import '../domain/entities/service_class.dart';
import '../domain/entities/stage.dart';
import '../domain/exceptions/service_branding_exception.dart';
import '../domain/repositories/service_repository.dart';
import 'local_service_repository.dart';
import 'logo_cache_policy.dart';
import 'supabase_service_repository.dart';

class OfflineFirstServiceRepository implements ServiceRepository {
  OfflineFirstServiceRepository({
    required this.local,
    required this.remote,
    required this.queue,
    ConnectivityService? connectivity,
  }) : _connectivity = connectivity ?? ConnectivityServiceImpl();

  final LocalServiceRepository local;
  final SupabaseServiceRepository remote;
  final SyncQueueRepository queue;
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
  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) async {
    await local.updateMeetingStartTime(
      serviceId: serviceId,
      meetingStartTime: meetingStartTime,
    );
    await queue.enqueue(
      SyncOperation(
        operationId: 'service-settings-$serviceId',
        entityType: 'service',
        operationType: 'update',
        payloadJson: jsonEncode({
          'id': serviceId,
          'meeting_start_time': meetingStartTime,
        }),
      ),
    );
  }

  @override
  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) async {
    await local.updateMeetingSchedule(
      serviceId: serviceId,
      meetingStartTime: meetingStartTime,
      meetingFrequency: meetingFrequency,
      meetingWeekday: meetingWeekday,
      meetingMonthDay: meetingMonthDay,
      earlyAttendanceMinutes: earlyAttendanceMinutes,
    );
    await queue.enqueue(
      SyncOperation(
        operationId: 'service-settings-$serviceId',
        entityType: 'service',
        operationType: 'update',
        payloadJson: jsonEncode({
          'id': serviceId,
          'meeting_start_time': meetingStartTime,
          'meeting_frequency': meetingFrequency,
          'meeting_weekday': meetingWeekday,
          'meeting_month_day': meetingMonthDay,
          'early_attendance_minutes': earlyAttendanceMinutes,
        }),
      ),
    );
  }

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
      () => remote.updateBranding(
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
    await local.updateCachedBranding(
      serviceId: serviceId,
      nameEn: nameEn,
      description: description,
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      accentColor: accentColor,
      paletteSource: paletteSource,
      updatePalette: updatePalette,
    );
    final refreshed = await remote.getService(serviceId);
    if (refreshed != null) await local.cacheService(refreshed);
  }

  @override
  Future<String> uploadLogo(
    String serviceId,
    Uint8List bytes,
    String mimeType,
  ) async {
    final logoPath = await _runOnline(
      () => remote.uploadLogo(serviceId, bytes, mimeType),
    );
    final refreshed = await remote.getService(serviceId);
    if (refreshed != null) await local.cacheService(refreshed);
    await local.cacheLogoBytes(
      serviceId: serviceId,
      logoPath: logoPath,
      logoVersion: refreshed?.logoVersion,
      bytes: bytes,
    );
    return logoPath;
  }

  @override
  Future<Uint8List> downloadLogoBytes(String logoPath) async {
    if (!await _connectivity.isOnline) {
      final cached = await local.getLogoBytes(logoPath);
      if (cached != null) return cached;
      throw const ServiceBrandingOfflineException(
        'This service logo has not been downloaded for offline use yet.',
      );
    }

    try {
      final bytes = await remote.downloadLogoBytes(logoPath);
      final serviceId = await local.getServiceIdForLogoPath(logoPath) ??
          logoPath.split('/').first;
      final cachedService = await local.getService(serviceId);
      await local.cacheLogoBytes(
        serviceId: serviceId,
        logoPath: logoPath,
        logoVersion: cachedService?.logoVersion,
        bytes: bytes,
      );
      return bytes;
    } catch (_) {
      final cached = await local.getLogoBytes(logoPath);
      if (cached != null) return cached;
      if (!await _connectivity.isOnline) {
        throw const ServiceBrandingOfflineException(
          'The logo has not been downloaded for offline use yet.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> removeLogo(String serviceId) async {
    await _runOnline(() => remote.removeLogo(serviceId));
    await local.removeLogoBytes(serviceId);
    await local.updateCachedLogoPath(serviceId, null, logoVersion: null);
    final refreshed = await remote.getService(serviceId);
    if (refreshed != null) await local.cacheService(refreshed);
  }

  @override
  Future<void> refreshReportingPeriods(String serviceId) async {
    final rows = await remote.fetchReportingPeriods(serviceId);
    await local.cacheReportingPeriods(
      rows
          .map(
            (row) => CachedReportingPeriodsCompanion.insert(
              id: row['id'] as String,
              serviceId: row['service_id'] as String,
              name: row['name'] as String,
              type: row['type'] as String,
              startDate: row['start_date'] as String,
              endDate: row['end_date'] as String,
              cachedAt: DateTime.now(),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<CachedReportingPeriod>> getReportingPeriods(String serviceId) =>
      local.getReportingPeriods(serviceId);

  @override
  Future<Service?> getService(String serviceId) async {
    try {
      final remoteValue = await remote.getService(serviceId);
      if (remoteValue != null) {
        final cachedLogo = await local.getLogoCacheMetadata(serviceId);
        await local.cacheService(remoteValue);
        final logoPath = remoteValue.logoPath;
        if (logoPath == null) {
          await local.removeLogoBytes(serviceId);
        } else if (LogoCachePolicy.shouldRefresh(
          remoteLogoPath: logoPath,
          remoteLogoVersion: remoteValue.logoVersion,
          cachedLogoPath: cachedLogo?['logo_path'] as String?,
          cachedLogoVersion: cachedLogo?['logo_version'] as int?,
        )) {
          try {
            final bytes = await remote.downloadLogoBytes(logoPath);
            await local.cacheLogoBytes(
              serviceId: serviceId,
              logoPath: logoPath,
              logoVersion: remoteValue.logoVersion,
              bytes: bytes,
            );
          } catch (_) {
            // Metadata remains usable; the previous cache remains available
            // until the replacement download succeeds.
          }
        }
        return remoteValue;
      }
    } catch (_) {
      // Fall back to cached service metadata and branding while offline.
    }
    return local.getService(serviceId);
  }

  @override
  Stream<List<Stage>> watchStages(String serviceId) =>
      local.watchStages(serviceId);

  @override
  Stream<List<ServiceClass>> watchClasses(String stageId) =>
      local.watchClasses(stageId);

  @override
  Future<void> refreshStages(String serviceId) async {
    final values = await remote.fetchStages(serviceId);
    await local.cacheStages(values);
  }

  @override
  Future<void> refreshClasses(String stageId) async {
    final values = await remote.fetchClasses(stageId);
    await local.cacheClasses(values);
  }

  @override
  Future<List<Stage>> getStages(String serviceId) => local.getStages(serviceId);

  @override
  Future<List<ServiceClass>> getClasses(String stageId) =>
      local.getClasses(stageId);

  @override
  Future<void> deleteStage(String id) => local.deleteStage(id);

  @override
  Future<void> deleteClass(String id) => local.deleteClass(id);

  @override
  Future<void> addReportingPeriod({
    required String serviceId,
    required String name,
    required String type,
    required String startDate,
    required String endDate,
  }) async {
    final id = const Uuid().v4();
    await local.cacheReportingPeriods([
      CachedReportingPeriodsCompanion.insert(
        id: id,
        serviceId: serviceId,
        name: name,
        type: type,
        startDate: startDate,
        endDate: endDate,
        cachedAt: DateTime.now(),
      ),
    ]);
    await queue.enqueue(
      SyncOperation(
        operationId: id,
        entityType: 'reporting_period',
        operationType: 'insert',
        payloadJson: jsonEncode({
          'id': id,
          'service_id': serviceId,
          'name': name,
          'type': type,
          'start_date': startDate,
          'end_date': endDate,
        }),
      ),
    );
  }
}
