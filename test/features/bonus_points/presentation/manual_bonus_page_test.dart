import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/features/bonus_points/bonus_points.dart';

class _FakeManualBonusRepository implements ManualBonusRepository {
  int awardCalls = 0;
  int reverseCalls = 0;
  int settingsCalls = 0;
  int? savedMaximum;
  List<String>? savedRoles;

  @override
  Future<ManualBonusAccess> getAccess(String serviceId) async =>
      ManualBonusAccess.denied;

  @override
  Future<List<ManualBonusStudent>> getStudents(String serviceId) async =>
      const [_student];

  @override
  Future<ManualBonusSettings> getSettings(String serviceId) async =>
      const ManualBonusSettings(
        bonusRoles: ['overall_leader', 'class_leader'],
        maxBonusPoints: 100,
      );

  @override
  Future<void> setSettings({
    required String serviceId,
    required List<String> bonusRoles,
    required int maxBonusPoints,
  }) async {
    settingsCalls++;
    savedRoles = bonusRoles;
    savedMaximum = maxBonusPoints;
  }

  @override
  Future<ManualBonusAwardResult> award({
    required String serviceId,
    required String studentId,
    required int points,
    required String reason,
    required String operationId,
  }) async {
    awardCalls++;
    return ManualBonusAwardResult(
      transactionId: 'bonus-transaction-1',
      newTotal: points + 12,
      studentDisplayName: 'أحمد',
      createdAt: DateTime(2026, 12, 17),
    );
  }

  @override
  Future<ManualBonusAwardResult> reverse({
    required String serviceId,
    required String transactionId,
    required String operationId,
    required String reason,
  }) async {
    reverseCalls++;
    return ManualBonusAwardResult(
      transactionId: 'reversal-1',
      newTotal: 2,
      studentDisplayName: 'أحمد',
      createdAt: DateTime(2026, 12, 17),
    );
  }

  @override
  Future<ManualBonusHistory> getHistory({
    required String serviceId,
    required String studentId,
    int limit = 50,
    int offset = 0,
  }) async => _history;
}

final _history = ManualBonusHistory(
  currentTotal: 12,
  transactions: [
    ManualBonusHistoryEntry(
      transactionId: 'bonus-transaction-1',
      points: 12,
      reason: 'مشاركة مميزة',
      awarderName: 'أمين الخدمة',
      createdAt: DateTime(2026, 12, 16),
      isReversed: false,
    ),
  ],
);

const _student = ManualBonusStudent(
  id: 'student-1',
  name: 'أحمد',
  membershipStatus: 'active',
  grade: 'الصف الخامس',
);

Future<void> _pumpPage(
  WidgetTester tester, {
  required String role,
  required _FakeManualBonusRepository repository,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        manualBonusRepositoryProvider.overrideWithValue(repository),
        manualBonusSettingsProvider('service-1').overrideWith(
          (ref) async => const ManualBonusSettings(
            bonusRoles: ['overall_leader', 'class_leader'],
            maxBonusPoints: 100,
          ),
        ),
        manualBonusStudentsProvider('service-1').overrideWith(
          (ref) async => const [_student],
        ),
        manualBonusAccessProvider('service-1').overrideWith(
          (ref) async => ManualBonusAccess(
            role: role,
            isAllowedRole: true,
          ),
        ),
        manualBonusHistoryProvider((
          serviceId: 'service-1',
          studentId: 'student-1',
        )).overrideWith((ref) async => _history),
      ],
      child: const MaterialApp(
        home: ManualBonusPage(serviceId: 'service-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('manual_bonus_student_search')),
    'أحمد',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('manual_bonus_student_student-1')));
  await tester.pumpAndSettle();
}


Finder _manualBonusScrollable() {
  return find.descendant(
    of: find.byKey(const Key('manual_bonus_page_scroll_view')),
    matching: find.byType(Scrollable),
  ).first;
}

void main() {
  group('ManualBonusPage', () {
    testWidgets('submits an award with the selected student and reason', (
      tester,
    ) async {
      final repository = _FakeManualBonusRepository();
      await _pumpPage(
        tester,
        role: 'class_leader',
        repository: repository,
      );

      await tester.enterText(
        find.byKey(const Key('manual_bonus_points')),
        '5',
      );
      await tester.enterText(
        find.byKey(const Key('manual_bonus_reason')),
        'مشاركة في الخدمة',
      );
      await tester.ensureVisible(find.byKey(const Key('manual_bonus_submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manual_bonus_submit')));
      await tester.pumpAndSettle();

      expect(repository.awardCalls, 1);
      expect(find.textContaining('الرصيد الحالي: 17 نقطة'), findsOneWidget);
    });

    testWidgets('shows per-student history and hides reversal from class leaders', (
      tester,
    ) async {
      final repository = _FakeManualBonusRepository();
      await _pumpPage(
        tester,
        role: 'class_leader',
        repository: repository,
      );

      await tester.scrollUntilVisible(
        find.text('سجل المكافآت'),
        250,
        scrollable: _manualBonusScrollable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('سجل المكافآت'), findsOneWidget);
      expect(find.text('مشاركة مميزة'), findsOneWidget);
      expect(find.text('الرصيد الحالي في الموسم المفتوح: 12 نقطة.'), findsOneWidget);
      expect(find.text('عكس المكافأة'), findsNothing);
      expect(find.byKey(const Key('manual_bonus_save_settings')), findsNothing);
    });

    testWidgets('overall leader can reverse and manage bonus settings', (
      tester,
    ) async {
      final repository = _FakeManualBonusRepository();
      await _pumpPage(
        tester,
        role: 'overall_leader',
        repository: repository,
      );

      await tester.scrollUntilVisible(
        find.text('عكس المكافأة'),
        250,
        scrollable: _manualBonusScrollable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('عكس المكافأة'), findsOneWidget);
      expect(find.byKey(const Key('manual_bonus_save_settings')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('manual_bonus_maximum')),
        '80',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('manual_bonus_save_settings')),
        250,
        scrollable: _manualBonusScrollable(),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manual_bonus_save_settings')));
      await tester.pumpAndSettle();

      expect(repository.settingsCalls, 1);
      expect(repository.savedMaximum, 80);
      expect(find.text('تم حفظ إعدادات نقاط المكافآت.'), findsOneWidget);
    });
  });
}
