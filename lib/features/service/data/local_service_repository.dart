import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/entities/service.dart';
import '../domain/entities/service_class.dart';
import '../domain/entities/stage.dart';

class LocalServiceRepository {
  LocalServiceRepository(this._db);

  final AppDatabase _db;

  Future<Service?> getService(String serviceId) async {
    final row = await (_db.select(
      _db.cachedServices,
    )..where((t) => t.id.equals(serviceId))).getSingleOrNull();

    if (row == null) return null;

    final brandingRows = await _db.customSelect(
      '''
      SELECT name_en, description, logo_path, logo_version, primary_color, secondary_color,
             accent_color, palette_source
      FROM cached_services WHERE id = ?
      ''',
      variables: [Variable.withString(serviceId)],
    ).getSingle();
    final schedule = row.meetingStartTime.split('|');

    return Service(
      id: row.id,
      name: row.name,
      churchName: row.churchName,
      meetingStartTime: schedule[0],
      meetingFrequency: schedule.length > 1 ? schedule[1] : 'weekly',
      meetingWeekday: schedule.length > 2 ? int.tryParse(schedule[2]) ?? 5 : 5,
      meetingMonthDay: schedule.length > 3 ? int.tryParse(schedule[3]) ?? 1 : 1,
      earlyAttendanceMinutes:
          schedule.length > 4 ? int.tryParse(schedule[4]) ?? 15 : 15,
      nameEn: brandingRows.read<String?>('name_en'),
      description: brandingRows.read<String?>('description'),
      logoPath: brandingRows.read<String?>('logo_path'),
      logoVersion: brandingRows.read<int?>('logo_version'),
      primaryColor: brandingRows.read<String?>('primary_color'),
      secondaryColor: brandingRows.read<String?>('secondary_color'),
      accentColor: brandingRows.read<String?>('accent_color'),
      paletteSource: PaletteSource.values.firstWhere(
        (value) => value.name == brandingRows.read<String?>('palette_source'),
        orElse: () => PaletteSource.auto,
      ),
    );
  }

  Future<String?> getServiceIdForLogoPath(String logoPath) async {
    final row = await _db.customSelect(
      'SELECT id FROM cached_services WHERE logo_path = ? LIMIT 1',
      variables: [Variable.withString(logoPath)],
    ).getSingleOrNull();
    return row?.read<String>('id');
  }

  Future<Map<String, Object?>?> getLogoCacheMetadata(String serviceId) async {
    final row = await _db.customSelect(
      'SELECT logo_path, logo_version FROM cached_service_logo_bytes WHERE service_id = ?',
      variables: [Variable.withString(serviceId)],
    ).getSingleOrNull();
    if (row == null) return null;
    return {
      'logo_path': row.read<String>('logo_path'),
      'logo_version': row.read<int?>('logo_version'),
    };
  }

  Future<Uint8List?> getLogoBytes(String logoPath) async {
    final row = await _db.customSelect(
      'SELECT bytes FROM cached_service_logo_bytes WHERE logo_path = ? LIMIT 1',
      variables: [Variable.withString(logoPath)],
    ).getSingleOrNull();
    if (row == null) return null;
    return Uint8List.fromList(row.read<Uint8List>('bytes'));
  }

  Future<void> cacheLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
    required Uint8List bytes,
  }) async {
    await _db.customStatement(
      '''
      INSERT OR REPLACE INTO cached_service_logo_bytes
        (service_id, logo_path, logo_version, bytes, cached_at)
      VALUES (?, ?, ?, ?, ?)
      ''',
      [
        Variable.withString(serviceId),
        Variable.withString(logoPath),
        Variable.withInt(logoVersion),
        Variable<Uint8List>(bytes),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
      ],
    );
  }

  Future<void> removeLogoBytes(String serviceId) async {
    await _db.customStatement(
      'DELETE FROM cached_service_logo_bytes WHERE service_id = ?',
      [Variable.withString(serviceId)],
    );
  }

  Future<void> updateCachedBranding({
    required String serviceId,
    required String? nameEn,
    required String? description,
    required String? primaryColor,
    required String? secondaryColor,
    required String? accentColor,
    required PaletteSource paletteSource,
    bool updatePalette = true,
  }) async {
    if (!updatePalette) {
      await _db.customStatement(
        'UPDATE cached_services SET name_en = ?, description = ?, cached_at = ? WHERE id = ?',
        [
          Variable.withString(nameEn),
          Variable.withString(description),
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
          Variable.withString(serviceId),
        ],
      );
      return;
    }
    await _db.customStatement(
      '''
      UPDATE cached_services
      SET name_en = ?, description = ?, primary_color = ?,
          secondary_color = ?, accent_color = ?, palette_source = ?, cached_at = ?
      WHERE id = ?
      ''',
      [
        Variable.withString(nameEn),
        Variable.withString(description),
        Variable.withString(primaryColor),
        Variable.withString(secondaryColor),
        Variable.withString(accentColor),
        Variable.withString(paletteSource.name),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        Variable.withString(serviceId),
      ],
    );
  }

  Future<void> updateCachedLogoPath(
    String serviceId,
    String? logoPath, {
    int? logoVersion,
  }) async {
    await _db.customStatement(
      'UPDATE cached_services SET logo_path = ?, logo_version = ?, cached_at = ? WHERE id = ?',
      [
        Variable.withString(logoPath),
        Variable.withInt(logoVersion),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        Variable.withString(serviceId),
      ],
    );
  }

  Stream<List<Stage>> watchStages(String serviceId) {
    return (_db.select(_db.cachedStages)
          ..where((t) => t.serviceId.equals(serviceId))
          ..orderBy([(t) => OrderingTerm(expression: t.name)]))
        .watch()
        .map(
          (rows) => rows
              .map(
                (row) =>
                    Stage(id: row.id, serviceId: row.serviceId, name: row.name),
              )
              .toList(),
        );
  }

  Stream<List<ServiceClass>> watchClasses(String stageId) {
    return (_db.select(_db.cachedClasses)
          ..where((t) => t.stageId.equals(stageId))
          ..orderBy([(t) => OrderingTerm(expression: t.name)]))
        .watch()
        .map(
          (rows) => rows
              .map(
                (row) => ServiceClass(
                  id: row.id,
                  stageId: row.stageId,
                  name: row.name,
                ),
              )
              .toList(),
        );
  }

  Future<List<Stage>> getStages(String serviceId) =>
      watchStages(serviceId).first;

  Future<List<ServiceClass>> getClasses(String stageId) =>
      watchClasses(stageId).first;

  Future<void> deleteStage(String stageId) async {
    await (_db.delete(
      _db.cachedClasses,
    )..where((t) => t.stageId.equals(stageId))).go();
    await (_db.delete(
      _db.cachedStages,
    )..where((t) => t.id.equals(stageId))).go();
  }

  Future<void> deleteClass(String classId) async {
    await (_db.delete(
      _db.cachedClasses,
    )..where((t) => t.id.equals(classId))).go();
  }

  Future<void> updateMeetingStartTime({
    required String serviceId,
    required String meetingStartTime,
  }) async {
    final current = await getService(serviceId);
    if (current == null) return;
    await cacheService(
      Service(
        id: current.id,
        name: current.name,
        churchName: current.churchName,
        meetingStartTime: meetingStartTime,
        meetingFrequency: current.meetingFrequency,
        meetingWeekday: current.meetingWeekday,
        meetingMonthDay: current.meetingMonthDay,
        earlyAttendanceMinutes: current.earlyAttendanceMinutes,
        nameEn: current.nameEn,
        description: current.description,
        logoPath: current.logoPath,
        logoVersion: current.logoVersion,
        primaryColor: current.primaryColor,
        secondaryColor: current.secondaryColor,
        accentColor: current.accentColor,
        paletteSource: current.paletteSource,
      ),
    );
  }

  Future<void> updateMeetingSchedule({
    required String serviceId,
    required String meetingStartTime,
    required String meetingFrequency,
    required int meetingWeekday,
    required int meetingMonthDay,
    required int earlyAttendanceMinutes,
  }) async {
    final current = await getService(serviceId);
    if (current == null) return;
    await cacheService(
      Service(
        id: current.id,
        name: current.name,
        churchName: current.churchName,
        meetingStartTime: meetingStartTime,
        meetingFrequency: meetingFrequency,
        meetingWeekday: meetingWeekday,
        meetingMonthDay: meetingMonthDay,
        earlyAttendanceMinutes: earlyAttendanceMinutes,
        nameEn: current.nameEn,
        description: current.description,
        logoPath: current.logoPath,
        logoVersion: current.logoVersion,
        primaryColor: current.primaryColor,
        secondaryColor: current.secondaryColor,
        accentColor: current.accentColor,
        paletteSource: current.paletteSource,
      ),
    );
  }

  Future<void> cacheReportingPeriods(
    List<CachedReportingPeriodsCompanion> periods,
  ) async {
    await _db.batch((batch) {
      for (final period in periods) {
        batch.insert(
          _db.cachedReportingPeriods,
          period,
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<List<CachedReportingPeriod>> getReportingPeriods(String serviceId) =>
      (_db.select(_db.cachedReportingPeriods)
            ..where((t) => t.serviceId.equals(serviceId))
            ..orderBy([(t) => OrderingTerm(expression: t.startDate)]))
          .get();

  Future<void> cacheService(Service service) async {
    await _db
        .into(_db.cachedServices)
        .insertOnConflictUpdate(
          CachedServicesCompanion.insert(
            id: service.id,
            name: service.name,
            churchName: service.churchName,
            // Preserve the established pipe-separated meeting schedule format.
            meetingStartTime:
                '${service.meetingStartTime}|${service.meetingFrequency}|${service.meetingWeekday}|${service.meetingMonthDay}|${service.earlyAttendanceMinutes}',
            cachedAt: DateTime.now(),
          ),
        );
    await _db.customStatement(
      '''
      UPDATE cached_services
      SET name_en = ?, description = ?, logo_path = ?, logo_version = ?, primary_color = ?,
          secondary_color = ?, accent_color = ?, palette_source = ?
      WHERE id = ?
      ''',
      [
        Variable.withString(service.nameEn),
        Variable.withString(service.description),
        Variable.withString(service.logoPath),
        Variable.withInt(service.logoVersion),
        Variable.withString(service.primaryColor),
        Variable.withString(service.secondaryColor),
        Variable.withString(service.accentColor),
        Variable.withString(service.paletteSource.name),
        Variable.withString(service.id),
      ],
    );
  }

  Future<void> cacheStages(List<Stage> stages) async {
    await _db.batch((batch) {
      for (final stage in stages) {
        batch.insert(
          _db.cachedStages,
          CachedStagesCompanion.insert(
            id: stage.id,
            serviceId: stage.serviceId,
            name: stage.name,
            cachedAt: DateTime.now(),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> cacheClasses(List<ServiceClass> classes) async {
    await _db.batch((batch) {
      for (final item in classes) {
        batch.insert(
          _db.cachedClasses,
          CachedClassesCompanion.insert(
            id: item.id,
            stageId: item.stageId,
            name: item.name,
            cachedAt: DateTime.now(),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }
}
