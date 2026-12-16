import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'connection/testing_database_connection.dart';

part 'app_database.g.dart';

class CachedProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get authUserId => text()();
  TextColumn get serviceId => text()();
  TextColumn get name => text()();
  TextColumn get role => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get birthDate => text().nullable()();
  TextColumn get workStudy => text().nullable()();
  TextColumn get accountStatus => text()();
  BoolColumn get mustChangePassword =>
      boolean().withDefault(const Constant(false))();
  TextColumn get stageId => text().nullable()();
  TextColumn get classId => text().nullable()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Service metadata cache. Branding extension columns are added by the
/// version-17 and version-18 raw-SQL migrations and read through parameterized customSelect
/// queries so the existing generated Drift mappings remain stable.
class CachedServices extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get churchName => text()();
  TextColumn get meetingStartTime => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedStages extends Table {
  TextColumn get id => text()();
  TextColumn get serviceId => text()();
  TextColumn get name => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedClasses extends Table {
  TextColumn get id => text()();
  TextColumn get stageId => text()();
  TextColumn get name => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedStudents extends Table {
  TextColumn get id => text()();
  TextColumn get serviceId => text()();
  TextColumn get currentClassId => text().nullable()();
  TextColumn get proposedClassId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get birthDate => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get school => text().nullable()();
  TextColumn get grade => text().nullable()();
  TextColumn get enrollmentAt => text().nullable()();
  TextColumn get approvalStatus => text()();
  BoolColumn get isDeacon => boolean().withDefault(const Constant(false))();
  TextColumn get photoPath => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get membershipId => text().nullable()();
  TextColumn get identityServiceId => text().nullable()();
  TextColumn get membershipStatus => text().withDefault(const Constant('active'))();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedServiceStudents extends Table {
  TextColumn get id => text()();
  TextColumn get studentId => text()();
  TextColumn get serviceId => text()();
  TextColumn get classId => text().nullable()();
  TextColumn get proposedClassId => text().nullable()();
  TextColumn get enrollmentDate => text()();
  TextColumn get status => text()();
  TextColumn get school => text().nullable()();
  TextColumn get grade => text().nullable()();
  BoolColumn get isDeacon => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();
  TextColumn get studentName => text().withDefault(const Constant(''))();
  TextColumn get birthDate => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get photoPath => text().nullable()();
  TextColumn get identityServiceId => text().nullable()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedStudentSensitiveData extends Table {
  TextColumn get studentId => text()();
  TextColumn get fatherJob => text().nullable()();
  TextColumn get fatherPhone => text().nullable()();
  TextColumn get motherName => text().nullable()();
  TextColumn get motherJob => text().nullable()();
  TextColumn get motherPhone => text().nullable()();
  IntColumn get familySize => integer().nullable()();
  IntColumn get birthOrder => integer().nullable()();
  TextColumn get confessor => text().nullable()();
  TextColumn get medicalNotes => text().nullable()();
  TextColumn get financialStatus => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get addressBuilding => text().nullable()();
  TextColumn get addressStreet => text().nullable()();
  TextColumn get addressFloor => text().nullable()();
  TextColumn get addressApartment => text().nullable()();
  TextColumn get confidentialNotes => text().nullable()();
  TextColumn get studyYear => text().nullable()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {studentId};
}

class CachedMeetings extends Table {
  TextColumn get id => text()();
  TextColumn get serviceId => text()();
  TextColumn get meetingDate => text()();
  TextColumn get startTime => text()();
  TextColumn get name => text().withDefault(const Constant('اجتماع الخدمة'))();
  TextColumn get scheduleId => text().nullable()();
  DateTimeColumn get cachedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedAttendanceRecords extends Table {
  TextColumn get id => text()();
  TextColumn get meetingId => text()();
  TextColumn get studentId => text()();
  TextColumn get serviceId => text().nullable()();
  TextColumn get serviceStudentId => text().nullable()();
  TextColumn get classIdAtAttendance => text()();
  DateTimeColumn get checkedInAt => dateTime()();
  TextColumn get recordedBy => text()();
  TextColumn get clientOperationId => text()();
  TextColumn get syncState => text().withDefault(const Constant('pending'))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedFollowUpRecords extends Table {
  TextColumn get id => text()();
  TextColumn get studentId => text()();
  TextColumn get serviceId => text().nullable()();
  TextColumn get serviceStudentId => text().nullable()();
  TextColumn get createdBy => text()();
  TextColumn get followUpDate => text()();
  TextColumn get contactStatus => text()();
  TextColumn get contactMethod => text().nullable()();
  TextColumn get absenceReason => text().nullable()();
  TextColumn get studentResponse => text().nullable()();
  TextColumn get parentResponse => text().nullable()();
  TextColumn get actionRequired => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get anotherFollowUpNeeded =>
      boolean().withDefault(const Constant(false))();
  TextColumn get nextFollowUpDate => text().nullable()();
  TextColumn get clientOperationId => text()();
  DateTimeColumn get cachedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedFollowUpCases extends Table {
  TextColumn get id => text()();
  TextColumn get serviceId => text()();
  TextColumn get studentId => text()();
  TextColumn get serviceStudentId => text().nullable()();
  TextColumn get classId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  TextColumn get priority => text()();
  TextColumn get status => text()();
  TextColumn get caseType => text().withDefault(const Constant('general'))();
  TextColumn get createdBy => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get resolvedAt => dateTime().nullable()();
  DateTimeColumn get closedAt => dateTime().nullable()();
  TextColumn get clientOperationId => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedFollowUpCaseAssignments extends Table {
  TextColumn get id => text()();
  TextColumn get caseId => text()();
  TextColumn get servantId => text()();
  TextColumn get assignedBy => text()();
  DateTimeColumn get assignedAt => dateTime()();
  TextColumn get assignmentStatus =>
      text().withDefault(const Constant('active'))();
  DateTimeColumn get removedAt => dateTime().nullable()();
  TextColumn get clientOperationId => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedFollowUpActivities extends Table {
  TextColumn get id => text()();
  TextColumn get caseId => text()();
  TextColumn get activityType => text()();
  TextColumn get description => text()();
  TextColumn get createdBy => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get activityDate => text()();
  TextColumn get clientOperationId => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedReportingPeriods extends Table {
  TextColumn get id => text()();
  TextColumn get serviceId => text()();
  TextColumn get name => text()();
  TextColumn get type => text()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SyncQueueEntries extends Table {
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get operationType => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('pending'))();

  @override
  Set<Column<Object>> get primaryKey => {operationId};
}

@DriftDatabase(
  tables: [
    CachedProfiles,
    CachedServices,
    CachedStages,
    CachedClasses,
    CachedStudents,
    CachedServiceStudents,
    CachedStudentSensitiveData,
    CachedMeetings,
    CachedAttendanceRecords,
    CachedFollowUpRecords,
    CachedReportingPeriods,
    CachedFollowUpCases,
    CachedFollowUpCaseAssignments,
    CachedFollowUpActivities,
    SyncQueueEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase()
    : super(
        driftDatabase(
          name: 'church_service',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );
  AppDatabase.forTesting() : super(testingDatabaseConnection());
  AppDatabase.forTestingWithConnection(super.connection);

  static const currentSchemaVersion = 19;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _ensureServiceBrandingSchema();
      await _ensureServiceLogoVersionSchema();
      await _ensureCachedServiceFeaturesSchema();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(cachedServices);
        await m.createTable(cachedStages);
        await m.createTable(cachedClasses);
        await m.createTable(cachedStudents);
      }
      if (from < 3) {
        await m.createTable(cachedMeetings);
        await m.createTable(cachedAttendanceRecords);
      }
      if (from < 4) {
        await m.createTable(cachedFollowUpRecords);
      }
      if (from < 6) {
        await m.createTable(cachedReportingPeriods);
      }
      if (from < 5) {
        await m.addColumn(cachedProfiles, cachedProfiles.phone);
        await m.addColumn(cachedProfiles, cachedProfiles.birthDate);
        await m.addColumn(cachedProfiles, cachedProfiles.workStudy);
        await m.addColumn(cachedProfiles, cachedProfiles.mustChangePassword);
      }
      if (from < 7) {
        await m.addColumn(cachedStudents, cachedStudents.isDeacon);
        await m.createTable(cachedStudentSensitiveData);
      }
      if (from < 8) {
        await m.addColumn(cachedMeetings, cachedMeetings.name);
        await m.addColumn(cachedMeetings, cachedMeetings.scheduleId);
      }
      if (from < 9) {
        await m.createTable(cachedFollowUpCases);
        await m.createTable(cachedFollowUpCaseAssignments);
        await m.createTable(cachedFollowUpActivities);
      }
      if (from < 10) {
        await m.createTable(cachedServiceStudents);
      } else if (from < 11) {
        await m.addColumn(cachedServiceStudents, cachedServiceStudents.studentName);
        await m.addColumn(cachedServiceStudents, cachedServiceStudents.birthDate);
        await m.addColumn(cachedServiceStudents, cachedServiceStudents.phone);
        await m.addColumn(cachedServiceStudents, cachedServiceStudents.photoPath);
      }
      if (from < 12) {
        await m.addColumn(cachedStudents, cachedStudents.membershipId);
        await m.addColumn(cachedStudents, cachedStudents.membershipStatus);
      }
      if (from < 13) {
        await m.addColumn(cachedStudents, cachedStudents.identityServiceId);
      }
      if (from >= 10 && from < 14) {
        await m.addColumn(cachedServiceStudents, cachedServiceStudents.identityServiceId);
      }
      if (from < 14) {
        await customStatement('''
          INSERT OR IGNORE INTO cached_service_students (
            id, student_id, service_id, class_id, proposed_class_id,
            enrollment_date, status, school, grade, is_deacon, notes,
            student_name, birth_date, phone, photo_path,
            identity_service_id, cached_at
          )
          SELECT
            membership_id, id, service_id, current_class_id, proposed_class_id,
            COALESCE(enrollment_at, datetime(cached_at / 1000, 'unixepoch')),
            CASE
              WHEN membership_status = 'pending' THEN 'pending'
              WHEN membership_status = 'inactive' THEN 'inactive'
              WHEN approval_status = 'pending' THEN 'pending'
              ELSE 'active'
            END,
            school, grade, is_deacon, notes, name, birth_date, phone, photo_path,
            COALESCE(identity_service_id, service_id), cached_at
          FROM cached_students
          WHERE membership_id IS NOT NULL;
        ''');
      }
      if (from >= 3 && from < 15) {
        await m.addColumn(cachedAttendanceRecords, cachedAttendanceRecords.serviceId);
        await m.addColumn(cachedAttendanceRecords, cachedAttendanceRecords.serviceStudentId);
        await customStatement('''
          UPDATE cached_attendance_records
          SET service_id = (
            SELECT service_id FROM cached_meetings
            WHERE cached_meetings.id = cached_attendance_records.meeting_id
          )
          WHERE service_id IS NULL;
        ''');
        await customStatement('''
          UPDATE cached_attendance_records
          SET service_student_id = (
            SELECT css.id
            FROM cached_service_students css
            WHERE css.student_id = cached_attendance_records.student_id
              AND css.service_id = cached_attendance_records.service_id
            LIMIT 1
          )
          WHERE service_student_id IS NULL;
        ''');
      }
      if (from >= 4 && from < 16) {
        await m.addColumn(cachedFollowUpRecords, cachedFollowUpRecords.serviceId);
        await m.addColumn(cachedFollowUpRecords, cachedFollowUpRecords.serviceStudentId);
        await customStatement('''
          UPDATE cached_follow_up_records
          SET service_id = COALESCE(
            (
              SELECT service_id FROM cached_profiles
              WHERE cached_profiles.id = cached_follow_up_records.created_by
            ),
            (
              SELECT service_id FROM cached_students
              WHERE cached_students.id = cached_follow_up_records.student_id
            )
          )
          WHERE service_id IS NULL;
        ''');
        await customStatement('''
          UPDATE cached_follow_up_records
          SET service_student_id = (
            SELECT css.id FROM cached_service_students css
            WHERE css.student_id = cached_follow_up_records.student_id
              AND css.service_id = cached_follow_up_records.service_id
            LIMIT 1
          )
          WHERE service_student_id IS NULL;
        ''');
      }
      if (from >= 9 && from < 16) {
        await m.addColumn(cachedFollowUpCases, cachedFollowUpCases.serviceStudentId);
        await customStatement('''
          UPDATE cached_follow_up_cases
          SET service_student_id = (
            SELECT css.id FROM cached_service_students css
            WHERE css.student_id = cached_follow_up_cases.student_id
              AND css.service_id = cached_follow_up_cases.service_id
            LIMIT 1
          )
          WHERE service_student_id IS NULL;
        ''');
      }
      if (from < 17) {
        await _ensureServiceBrandingSchema();
      }
      if (from < 18) {
        await _ensureServiceLogoVersionSchema();
      }
      if (from < 19) {
        await _ensureCachedServiceFeaturesSchema();
      }
    },
  );

  /// Adds branding columns without rewriting any existing cached service data.
  /// Raw SQL is used so this additive cache extension does not require a
  /// generated Drift table rewrite; all reads/writes remain parameterized.
  Future<void> _ensureServiceBrandingSchema() async {
    await customStatement('ALTER TABLE cached_services ADD COLUMN name_en TEXT');
    await customStatement('ALTER TABLE cached_services ADD COLUMN description TEXT');
    await customStatement('ALTER TABLE cached_services ADD COLUMN logo_path TEXT');
    await customStatement('ALTER TABLE cached_services ADD COLUMN primary_color TEXT');
    await customStatement('ALTER TABLE cached_services ADD COLUMN secondary_color TEXT');
    await customStatement('ALTER TABLE cached_services ADD COLUMN accent_color TEXT');
    await customStatement(
      "ALTER TABLE cached_services ADD COLUMN palette_source TEXT NOT NULL DEFAULT 'auto'",
    );
    await customStatement('''
      CREATE TABLE IF NOT EXISTS cached_service_logo_bytes (
        service_id TEXT PRIMARY KEY NOT NULL,
        logo_path TEXT NOT NULL,
        logo_version INTEGER,
        bytes BLOB NOT NULL,
        cached_at INTEGER NOT NULL
      )
    ''');
  }

  /// Adds the logo revision to both metadata and binary cache records.
  Future<void> _ensureServiceLogoVersionSchema() async {
    final serviceColumns = await customSelect(
      'PRAGMA table_info(cached_services)',
    ).get();
    if (!serviceColumns.any((row) => row.read<String>('name') == 'logo_version')) {
      await customStatement(
        'ALTER TABLE cached_services ADD COLUMN logo_version INTEGER',
      );
    }

    final logoColumns = await customSelect(
      'PRAGMA table_info(cached_service_logo_bytes)',
    ).get();
    if (!logoColumns.any((row) => row.read<String>('name') == 'logo_version')) {
      await customStatement(
        'ALTER TABLE cached_service_logo_bytes ADD COLUMN logo_version INTEGER',
      );
    }
  }

  /// Reads the last complete or partial service-module snapshot from SQLite.
  /// Raw SQL keeps this additive cache extension independent of generated Drift
  /// mappings, matching the existing branding cache migration pattern.
  Future<Map<String, bool>> readCachedServiceFeatures(String serviceId) async {
    final rows = await customSelect(
      'SELECT feature_key, enabled FROM cached_service_features WHERE service_id = ?',
      variables: [Variable.withString(serviceId)],
    ).get();
    return {
      for (final row in rows)
        row.read<String>('feature_key'): row.read<int>('enabled') == 1,
    };
  }

  /// Upserts the current remote feature snapshot without deleting unknown
  /// future keys, so additive module migrations remain backward-compatible.
  Future<void> cacheServiceFeatures(
    String serviceId,
    Map<String, bool> features,
  ) async {
    final cachedAt = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      for (final entry in features.entries) {
        await customStatement(
          '''
          INSERT INTO cached_service_features (
            service_id, feature_key, enabled, cached_at
          ) VALUES (?, ?, ?, ?)
          ON CONFLICT(service_id, feature_key) DO UPDATE SET
            enabled = excluded.enabled,
            cached_at = excluded.cached_at
          ''',
          [
            Variable.withString(serviceId),
            Variable.withString(entry.key),
            Variable.withInt(entry.value ? 1 : 0),
            Variable.withInt(cachedAt),
          ],
        );
      }
    });
  }

  Future<void> _ensureCachedServiceFeaturesSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS cached_service_features (
        service_id TEXT NOT NULL,
        feature_key TEXT NOT NULL,
        enabled INTEGER NOT NULL CHECK (enabled IN (0, 1)),
        cached_at INTEGER NOT NULL,
        PRIMARY KEY (service_id, feature_key)
      )
    ''');
  }

}
