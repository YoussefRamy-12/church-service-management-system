import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/core/database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting();
  });

  tearDown(() async {
    await database.close();
  });

  test('schema version 19 creates a persistent service feature cache', () async {
    expect(AppDatabase.currentSchemaVersion, 19);

    await database.cacheServiceFeatures('service-1', {
      'attendance': true,
      'points_store': false,
    });

    expect(
      await database.readCachedServiceFeatures('service-1'),
      {'attendance': true, 'points_store': false},
    );
  });

  test('feature cache upserts values without deleting unrelated keys', () async {
    await database.cacheServiceFeatures('service-1', {
      'attendance': true,
      'reports': false,
    });
    await database.cacheServiceFeatures('service-1', {
      'attendance': false,
    });

    expect(
      await database.readCachedServiceFeatures('service-1'),
      {'attendance': false, 'reports': false},
    );
  });
}
