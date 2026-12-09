import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/service.dart';
import '../domain/entities/service_class.dart';
import '../domain/entities/stage.dart';
import '../domain/exceptions/service_branding_exception.dart';
import '../domain/validators/hex_color_validator.dart';
import 'service_mapper.dart';

class SupabaseServiceRepository {
  SupabaseServiceRepository(this._client);

  final SupabaseClient _client;

  static const _logoBucket = 'service-logos';
  static const _maxLogoBytes = 2 * 1024 * 1024;

  bool _lastLogoCleanupFailed = false;
  bool get lastLogoCleanupFailed => _lastLogoCleanupFailed;

  Future<void> updateServiceDetails({
    required String serviceId,
    required String name,
    required String churchName,
  }) async {
    final rows = await _client
        .from('services')
        .update({'name': name.trim(), 'church_name': churchName.trim()})
        .eq('id', serviceId)
        .select('id');
    if (rows.isEmpty) {
      throw StateError('Service update was rejected or not found.');
    }
  }

  /// Maps accepted upload MIME types to the exact extensions allowed by Storage.
  static String logoExtensionForMimeType(String mimeType) {
    return switch (mimeType.toLowerCase().trim()) {
      'image/png' => 'png',
      'image/jpeg' => 'jpg',
      'image/webp' => 'webp',
      _ => throw const ServiceBrandingValidationException(
        'Logo format must be PNG, JPEG, or WebP.',
      ),
    };
  }

  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) async {
    final rows = await _client
        .from('services')
        .update({'meeting_start_time': meetingStartTime})
        .eq('id', serviceId)
        .select('id');
    if (rows.isEmpty) {
      throw Exception('Service settings update was rejected.');
    }
  }

  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) async {
    final rows = await _client
        .from('services')
        .update({
          'meeting_start_time': meetingStartTime,
          'meeting_frequency': meetingFrequency,
          'meeting_weekday': meetingWeekday,
          'meeting_month_day': meetingMonthDay,
          'early_attendance_minutes': earlyAttendanceMinutes,
        })
        .eq('id', serviceId)
        .select('id');
    if (rows.isEmpty) throw Exception('Service schedule update was rejected.');
  }

  Future<void> updateBranding({
    required String serviceId,
    required String? nameEn,
    required String? description,
    required String? primaryColor,
    required String? secondaryColor,
    required String? accentColor,
    required PaletteSource paletteSource,
  }) async {
    for (final color in [primaryColor, secondaryColor, accentColor]) {
      if (!HexColorValidator.isValidOptional(color)) {
        throw const ServiceBrandingValidationException(
          'Colors must use the #RRGGBB HEX format.',
        );
      }
    }
    if (nameEn != null && nameEn.runes.length > 120) {
      throw const ServiceBrandingValidationException(
        'The English service name must not exceed 120 characters.',
      );
    }
    if (description != null && description.runes.length > 1000) {
      throw const ServiceBrandingValidationException(
        'The service description must not exceed 1000 characters.',
      );
    }

    final normalizedPrimary =
        HexColorValidator.normalizeOptional(primaryColor);
    final normalizedSecondary =
        HexColorValidator.normalizeOptional(secondaryColor);
    final normalizedAccent =
        HexColorValidator.normalizeOptional(accentColor);

    final rows = await _client
        .from('services')
        .update({
          'name_en': nameEn,
          'description': description,
          'primary_color': normalizedPrimary,
          'secondary_color': normalizedSecondary,
          'accent_color': normalizedAccent,
          'palette_source': paletteSource.name,
        })
        .eq('id', serviceId)
        .select('id');
    if (rows.isEmpty) {
      throw StateError('Service branding update was rejected or not found.');
    }
  }

  Future<String> uploadLogo(
    String serviceId,
    Uint8List bytes,
    String mimeType,
  ) async {
    if (bytes.isEmpty || bytes.length > _maxLogoBytes) {
      throw const ServiceBrandingValidationException(
        'The logo must be a non-empty image no larger than 2 MB.',
      );
    }
    _lastLogoCleanupFailed = false;
    final normalizedMimeType = mimeType.toLowerCase().trim();
    final extension = logoExtensionForMimeType(normalizedMimeType);

    final current = await getService(serviceId);
    if (current == null) throw StateError('Service was not found.');
    final path = '$serviceId/logo.$extension';

    await _client.storage.from(_logoBucket).uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: normalizedMimeType, upsert: true),
    );

    try {
      final rows = await _client
          .from('services')
          .update({
          'logo_path': path,
          'logo_version': DateTime.now().microsecondsSinceEpoch,
        })
        .eq('id', serviceId)
        .select('id');
      if (rows.isEmpty) {
        throw StateError('Service logo update was rejected or not found.');
      }
    } catch (_) {
      if (current.logoPath != path) {
        try {
          await _client.storage.from(_logoBucket).remove([path]);
        } catch (cleanupError) {
          debugPrint(
            'Non-fatal: failed to clean up uploaded service logo: $cleanupError',
          );
        }
      }
      rethrow;
    }

    if (current.logoPath != null && current.logoPath != path) {
      try {
        await _client.storage.from(_logoBucket).remove([current.logoPath!]);
      } catch (deleteError) {
        _lastLogoCleanupFailed = true;
        debugPrint(
          'Warning: new service logo saved, but previous logo could not be deleted: $deleteError',
        );
      }
    }
    return path;
  }

  Future<Uint8List> downloadLogoBytes(String logoPath) async {
    final bytes = await _client.storage.from(_logoBucket).download(logoPath);
    return Uint8List.fromList(bytes);
  }

  Future<void> removeLogo(String serviceId) async {
    final current = await getService(serviceId);
    if (current == null) throw StateError('Service was not found.');

    final rows = await _client
        .from('services')
        .update({'logo_path': null, 'logo_version': null})
        .eq('id', serviceId)
        .select('id');
    if (rows.isEmpty) {
      throw StateError('Service logo removal was rejected or not found.');
    }
    if (current.logoPath != null) {
      try {
        await _client.storage.from(_logoBucket).remove([current.logoPath!]);
      } catch (deleteError) {
        debugPrint(
          'Warning: service logo metadata cleared, but object deletion failed: $deleteError',
        );
      }
    }
  }

  Future<List<Map<String, dynamic>>> fetchReportingPeriods(
    String serviceId,
  ) async {
    return await _client
        .from('reporting_periods')
        .select('id, service_id, name, type, start_date, end_date')
        .eq('service_id', serviceId)
        .order('start_date');
  }

  Future<Service?> getService(String serviceId) async {
    final row = await _client
        .from('services')
        .select(
          'id, name, church_name, meeting_start_time, meeting_frequency, meeting_weekday, meeting_month_day, early_attendance_minutes, name_en, description, logo_path, primary_color, secondary_color, accent_color, palette_source, logo_version',
        )
        .eq('id', serviceId)
        .maybeSingle();

    if (row == null) return null;

    return ServiceMapper.fromSupabaseRow(row);
  }

  Stream<List<Stage>> watchStages(String serviceId) async* {
    yield await fetchStages(serviceId);
  }

  Future<List<Stage>> fetchStages(String serviceId) async {
    final rows = await _client
        .from('stages')
        .select('id, service_id, name')
        .eq('service_id', serviceId)
        .order('name');

    return rows
        .map(
          (row) => Stage(
            id: row['id'] as String,
            serviceId: row['service_id'] as String,
            name: row['name'] as String,
          ),
        )
        .toList();
  }

  Stream<List<ServiceClass>> watchClasses(String stageId) async* {
    yield await fetchClasses(stageId);
  }

  Future<List<ServiceClass>> fetchClasses(String stageId) async {
    final rows = await _client
        .from('classes')
        .select('id, stage_id, name')
        .eq('stage_id', stageId)
        .order('name');

    return rows
        .map(
          (row) => ServiceClass(
            id: row['id'] as String,
            stageId: row['stage_id'] as String,
            name: row['name'] as String,
          ),
        )
        .toList();
  }
}
