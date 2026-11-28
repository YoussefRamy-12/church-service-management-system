import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/database/connection/testing_database_connection.dart';
import 'package:church_service_management_system/core/sync/needs_attention_page.dart';
import 'package:church_service_management_system/core/sync/sync_engine_provider.dart';
import 'package:church_service_management_system/core/sync/sync_operation.dart';
import 'package:church_service_management_system/core/sync/sync_queue_repository.dart';

void main() {
  testWidgets('NeedsAttentionPage shows conflict and supports retry & discard', (
    tester,
  ) async {
    final db = AppDatabase(openTestingDatabaseConnection());
    addTearDown(db.close);
    final queue = SyncQueueRepository(db);

    await queue.enqueue(
      SyncOperation(
        operationId: 'op-dup-1',
        entityType: 'student',
        operationType: 'register_service_student_v2',
        payloadJson: jsonEncode({'p_name': 'أحمد إبراهيم'}),
      ),
    );
    await queue.markRetry('op-dup-1');
    await queue.markConflict('op-dup-1');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncQueueRepositoryProvider.overrideWithValue(queue),
        ],
        child: const MaterialApp(home: NeedsAttentionPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أحمد إبراهيم'), findsOneWidget);
    expect(find.textContaining('register_service_student_v2'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('تجاهل'), findsOneWidget);

    await tester.tap(find.text('تجاهل'));
    await tester.pumpAndSettle();
    expect(find.text('تأكيد التجاهل'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'تجاهل'));
    await tester.pumpAndSettle();
    expect(await queue.countByStatus('conflict'), 0);
  });
}
