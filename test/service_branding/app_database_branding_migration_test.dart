import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/features/service/data/local_service_repository.dart';

void main() {
  test('fresh install creates branding columns and logo byte cache', () async {
    final database = AppDatabase.forTesting();
    try {
      final columns = await database.customSelect('PRAGMA table_info(cached_services)').get();
      final names = columns.map((row) => row.read<String>('name')).toSet();
      expect(names, containsAll([
        'name_en', 'description', 'logo_path', 'logo_version',
        'primary_color', 'secondary_color', 'accent_color', 'palette_source',
      ]));
      final logoTable = await database.customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'cached_service_logo_bytes'",
      ).getSingleOrNull();
      expect(logoTable, isNotNull);
      final logoColumns = await database.customSelect('PRAGMA table_info(cached_service_logo_bytes)').get();
      expect(
        logoColumns.map((row) => row.read<String>('name')),
        containsAll(['service_id', 'logo_path', 'logo_version', 'bytes', 'cached_at']),
      );
    } finally {
      await database.close();
    }
  });

  test('v16 upgrade preserves cached service rows and pipe-separated schedule', () async {
    final connection = DatabaseConnection(
      NativeDatabase.memory(
        setup: (database) {
          database.execute('''
            CREATE TABLE cached_services (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              church_name TEXT NOT NULL,
              meeting_start_time TEXT NOT NULL,
              cached_at INTEGER NOT NULL
            )
          ''');
          database.execute(
            "INSERT INTO cached_services (id, name, church_name, meeting_start_time, cached_at) VALUES ('legacy-v16', 'خدمة قديمة', 'كنيسة', '15:00:00|weekly|5|1|15', 1765300000000)",
          );
          database.execute('PRAGMA user_version = 16');
        },
      ),
    );
    final database = AppDatabase.forTestingWithConnection(connection);
    try {
      final service = await LocalServiceRepository(database).getService('legacy-v16');
      expect(service, isNotNull);
      expect(service!.name, 'خدمة قديمة');
      expect(service.churchName, 'كنيسة');
      expect(service.meetingStartTime, '15:00:00');
      expect(service.meetingFrequency, 'weekly');
      expect(service.meetingWeekday, 5);
      expect(service.meetingMonthDay, 1);
      expect(service.earlyAttendanceMinutes, 15);
      expect(service.logoVersion, isNull);
    } finally {
      await database.close();
    }
  });
}
