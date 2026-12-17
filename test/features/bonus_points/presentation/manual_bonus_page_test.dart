import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/domain/entities/session_identity.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:church_service_management_system/features/bonus_points/bonus_points.dart';
import 'package:church_service_management_system/features/bonus_points/domain/manual_bonus_models.dart';
import 'package:church_service_management_system/features/bonus_points/domain/manual_bonus_repository.dart';
import 'package:church_service_management_system/features/students/domain/entities/student.dart';

class _FakeManualBonusRepository implements ManualBonusRepository {
  int awardCalls = 0;
  int reverseCalls = 0;
  int settingsCalls = 0;
  int? savedMaximum;
  List<String>? savedRoles;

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

const _history = ManualBonusHistory(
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

const _student = Student(
  id: 'student-1',
  serviceId: 'service-1',
  name: 'أحمد',
  approvalStatus: 'approved',
  membershipStatus: 'active',
  grade: 'الصف الخامس',
);

ServantProfile _profile(String role) => ServantProfile(
  id: 'profile-1',
  authUserId: 'user-1',
  serviceId: 'service-1',
  name: 'خادم الاختبار',
  role: role,
  accountStatus: 'active',
);

Future<void> _pumpPage(
  WidgetTester tester, {
  required String role,
  required _FakeManualBonusRepository repository,
}) async {
  final profile = _profile(role);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentSessionIdentityProvider.overrideWith(
          (ref) async => ServantIdentity(profile),
        ),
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
        manualBonusAccessProvider('service-1').overrideWith((ref) async => true),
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

      expect(find.text('عكس المكافأة'), findsOneWidget);
      expect(find.byKey(const Key('manual_bonus_save_settings')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('manual_bonus_maximum')),
        '80',
      );
      await tester.tap(find.byKey(const Key('manual_bonus_save_settings')));
      await tester.pumpAndSettle();

      expect(repository.settingsCalls, 1);
      expect(repository.savedMaximum, 80);
      expect(find.text('تم حفظ إعدادات نقاط المكافآت.'), findsOneWidget);
    });
  });
}
