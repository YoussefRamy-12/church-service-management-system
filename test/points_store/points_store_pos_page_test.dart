import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/core/network/connectivity_service.dart';
import 'package:church_service_management_system/features/auth/auth.dart';
import 'package:church_service_management_system/features/auth/domain/entities/system_admin_profile.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/pos_student.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/pos_transaction.dart';
import 'package:church_service_management_system/features/points_store/domain/entities/pos_transaction_result.dart';
import 'package:church_service_management_system/features/points_store/domain/exceptions/points_store_rpc_exception.dart';
import 'package:church_service_management_system/features/points_store/domain/repositories/points_store_pos_repository.dart';
import 'package:church_service_management_system/features/points_store/domain/validation/pos_amount_validator.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_pos_error_messages.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_pos_page.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_store_pos_providers.dart';

const _serviceId = 'service-1';
const _studentId = '4a6f6c42-cc8d-4a2d-9d8d-aedb2d0cb001';

class _FakeConnectivity implements ConnectivityService {
  const _FakeConnectivity(this.online);
  final bool online;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

class _FakeScanner extends StatelessWidget {
  const _FakeScanner({super.key, required this.onCode});
  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextButton(
          key: const Key('fake_valid_qr'),
          onPressed: () => onCode(_studentId),
          child: const Text('محاكاة بطاقة صحيحة'),
        ),
        TextButton(
          key: const Key('fake_invalid_qr'),
          onPressed: () => onCode('not-a-uuid'),
          child: const Text('محاكاة رمز غير صالح'),
        ),
      ],
    );
  }
}

class _FakePosRepository implements PointsStorePosRepository {
  int lookupCalls = 0;
  int spendCalls = 0;
  int undoCalls = 0;
  int historyCalls = 0;
  int operatorLookupCalls = 0;
  bool operatorActive = false;
  Object? operatorLookupError;
  int balance = 120;
  Object? spendError;
  Object? undoError;
  Completer<void>? spendGate;
  final List<String> spendOperationIds = [];
  final List<String> undoOperationIds = [];
  final List<String> lookedUpStudentIds = [];
  List<PosTransaction> history = [];
  PosTransactionResult spendResult = PosTransactionResult(
    transactionId: 'spend-tx-1',
    newBalance: 70,
    studentDisplayName: 'مينا فؤاد',
    createdAt: DateTime.utc(2026, 12, 14, 12),
  );
  PosTransactionResult undoResult = PosTransactionResult(
    transactionId: 'refund-tx-1',
    newBalance: 120,
    studentDisplayName: 'مينا فؤاد',
    createdAt: DateTime.utc(2026, 12, 14, 12, 1),
  );

  @override
  Future<bool> hasActiveOperator({
    required String serviceId,
    required String userId,
  }) async {
    operatorLookupCalls++;
    if (operatorLookupError != null) throw operatorLookupError!;
    return operatorActive;
  }

  @override
  Future<PosStudent> lookupStudent({
    required String serviceId,
    required String studentId,
  }) async {
    lookupCalls++;
    lookedUpStudentIds.add(studentId);
    return PosStudent(
      displayName: 'مينا فؤاد',
      className: 'فصل مارمرقس',
      membershipStatus: 'active',
      balance: balance,
    );
  }

  @override
  Future<PosTransactionResult> spendPoints({
    required String serviceId,
    required String studentId,
    required int amount,
    required String operationId,
    String? note,
  }) async {
    spendCalls++;
    spendOperationIds.add(operationId);
    final gate = spendGate;
    if (gate != null) await gate.future;
    final failure = spendError;
    if (failure != null) {
      spendError = null;
      throw failure;
    }
    history = [
      PosTransaction(
        transactionId: spendResult.transactionId,
        transactionType: 'spend',
        points: amount,
        studentDisplayName: spendResult.studentDisplayName,
        note: note,
        createdAt: spendResult.createdAt,
      ),
      ...history,
    ];
    return PosTransactionResult(
      transactionId: spendResult.transactionId,
      newBalance: balance - amount,
      studentDisplayName: spendResult.studentDisplayName,
      createdAt: spendResult.createdAt,
    );
  }

  @override
  Future<PosTransactionResult> undoSpend({
    required String serviceId,
    required String spendTransactionId,
    required String operationId,
  }) async {
    undoCalls++;
    undoOperationIds.add(operationId);
    final failure = undoError;
    if (failure != null) {
      undoError = null;
      throw failure;
    }
    final updatedSpendHistory = history
        .map((transaction) {
          if (transaction.transactionId != spendTransactionId) {
            return transaction;
          }
          return PosTransaction(
            transactionId: transaction.transactionId,
            transactionType: transaction.transactionType,
            points: transaction.points,
            studentDisplayName: transaction.studentDisplayName,
            note: transaction.note,
            createdAt: transaction.createdAt,
            sourceId: transaction.sourceId,
            isRefunded: true,
          );
        })
        .toList(growable: false);
    history = [
      PosTransaction(
        transactionId: undoResult.transactionId,
        transactionType: 'refund',
        points: 50,
        studentDisplayName: undoResult.studentDisplayName,
        note: null,
        createdAt: undoResult.createdAt,
        sourceId: spendTransactionId,
        isRefunded: false,
      ),
      ...updatedSpendHistory,
    ];
    return undoResult;
  }

  @override
  Future<List<PosTransaction>> getMyTransactions({
    required String serviceId,
    int limit = 50,
  }) async {
    historyCalls++;
    return history.take(limit).toList(growable: false);
  }
}

Widget _page({
  required _FakePosRepository repository,
  bool online = true,
}) {
  return ProviderScope(
    overrides: [
      pointsStorePosRepositoryProvider.overrideWithValue(repository),
      pointsStorePosConnectivityProvider.overrideWithValue(
        _FakeConnectivity(online),
      ),
      pointsStorePosAccessProvider.overrideWith(
        (ref, serviceId) async => true,
      ),
      pointsStoreQrScannerBuilderProvider.overrideWith(
        (ref) => ({required onCode, Key? key}) =>
            _FakeScanner(key: key, onCode: onCode),
      ),
    ],
    child: const MaterialApp(
      home: PointsStorePosPage(serviceId: _serviceId),
    ),
  );
}

Future<void> _pumpPosPage(
  WidgetTester tester, {
  required _FakePosRepository repository,
  bool online = true,
}) async {
  // The POS keypad is a lazy GridView. Give the complete keypad a deterministic
  // viewport so tests can tap its second row without depending on scroll state.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(_page(repository: repository, online: online));
  await tester.pumpAndSettle();
}

Future<void> _enterAmountAndScan(WidgetTester tester, String amount) async {
  for (final digit in amount.split('')) {
    final key = find.byKey(Key('pos_key_$digit'));
    if (key.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        key,
        100,
        scrollable: find.descendant(
          of: find.byType(GridView),
          matching: find.byType(Scrollable),
        ),
      );
    }
    await tester.tap(key);
    await tester.pump();
  }
  await tester.tap(find.byKey(const Key('pos_continue_to_scan')));
  await tester.pumpAndSettle();
}

Future<void> _scanValidStudent(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('fake_valid_qr')));
  await tester.pumpAndSettle();
}

void main() {
  group('PosAmountValidator', () {
    test('accepts Arabic and Latin digits and enforces 1..1000', () {
      expect(PosAmountValidator.parse('٥٠'), 50);
      expect(PosAmountValidator.parse('50'), 50);
      expect(PosAmountValidator.isValid('1'), isTrue);
      expect(PosAmountValidator.isValid('1000'), isTrue);
      expect(PosAmountValidator.isValid(''), isFalse);
      expect(PosAmountValidator.isValid('0'), isFalse);
      expect(PosAmountValidator.isValid('-1'), isFalse);
      expect(PosAmountValidator.isValid('1001'), isFalse);
    });
  });

  group('POS cashier flow', () {
    testWidgets('amount -> scan -> live confirmation -> receipt clears QR data', (
      tester,
    ) async {
      final repository = _FakePosRepository();
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);

      expect(repository.lookupCalls, 1);
      expect(repository.lookedUpStudentIds, [_studentId]);
      expect(find.text('مينا فؤاد'), findsOneWidget);
      expect(find.text('فصل مارمرقس'), findsOneWidget);
      expect(find.text('120 نقطة'), findsOneWidget);
      expect(find.text('70 نقطة'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();

      expect(repository.spendCalls, 1);
      expect(find.text('تم الخصم بنجاح'), findsOneWidget);
      expect(find.text('مينا فؤاد'), findsOneWidget);
      expect(find.text('70 نقطة'), findsOneWidget);
      expect(find.text(_studentId), findsNothing);
      expect(repository.spendOperationIds.single, matches(RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      )));
    });

    testWidgets('insufficient balance disables confirmation', (tester) async {
      final repository = _FakePosRepository()..balance = 20;
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);

      expect(find.text('الرصيد غير كافٍ'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(
          find.byKey(const Key('pos_confirm_spend')),
        ).onPressed,
        isNull,
      );
      expect(repository.spendCalls, 0);
    });

    testWidgets('invalid QR is ignored before any lookup', (tester) async {
      final repository = _FakePosRepository();
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '25');
      await tester.tap(find.byKey(const Key('fake_invalid_qr')));
      await tester.pumpAndSettle();

      expect(find.textContaining('رمز البطاقة غير صالح'), findsOneWidget);
      expect(repository.lookupCalls, 0);
    });

    testWidgets('unknown spend retry reuses operation ID; new sale gets a new ID', (
      tester,
    ) async {
      final repository = _FakePosRepository()
        ..spendError = const PointsStoreRpcException(unknownOutcome: true);
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();

      expect(repository.spendCalls, 1);
      final firstOperationId = repository.spendOperationIds.single;
      expect(find.byKey(const Key('pos_retry_spend')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pos_retry_spend')));
      await tester.pumpAndSettle();

      expect(repository.spendCalls, 2);
      expect(repository.spendOperationIds[1], firstOperationId);
      expect(find.text('تم الخصم بنجاح'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pos_new_sale')));
      await tester.pumpAndSettle();
      await _enterAmountAndScan(tester, '10');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();

      expect(repository.spendCalls, 3);
      expect(repository.spendOperationIds[2], isNot(firstOperationId));
    });

    testWidgets('double tap sends one spend request', (tester) async {
      final repository = _FakePosRepository()
        ..spendGate = Completer<void>();
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);

      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pump();

      expect(repository.spendCalls, 1);
      repository.spendGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('تم الخصم بنجاح'), findsOneWidget);
    });

    testWidgets('undo success displays refunded receipt', (tester) async {
      final repository = _FakePosRepository();
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_undo_receipt')));
      await tester.pumpAndSettle();

      expect(repository.undoCalls, 1);
      expect(find.text('تم رد النقاط بنجاح'), findsOneWidget);
      expect(find.text('120 نقطة'), findsOneWidget);
      final spend = repository.history.singleWhere((row) => row.isSpend);
      final refund = repository.history.singleWhere((row) => row.isRefund);
      expect(spend.isRefunded, isTrue);
      expect(refund.sourceId, spend.transactionId);
      expect(refund.isRefunded, isFalse);
    });

    testWidgets('unknown undo retry reuses its operation ID', (tester) async {
      final repository = _FakePosRepository()
        ..undoError = const PointsStoreRpcException(unknownOutcome: true);
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pos_undo_receipt')));
      await tester.pumpAndSettle();
      expect(repository.undoCalls, 1);
      final firstUndoOperationId = repository.undoOperationIds.single;
      expect(find.text('إعادة المحاولة'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pos_undo_receipt')));
      await tester.pumpAndSettle();

      expect(repository.undoCalls, 2);
      expect(repository.undoOperationIds[1], firstUndoOperationId);
      expect(find.text('تم رد النقاط بنجاح'), findsOneWidget);
    });

    testWidgets('undo window expiry shows mapped Arabic message', (tester) async {
      final repository = _FakePosRepository()
        ..undoError = const PointsStoreRpcException(
          code: '55000',
          backendMessage: 'pos_undo_window_expired',
        );
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_undo_receipt')));
      await tester.pumpAndSettle();

      expect(
        find.text('انتهت مهلة التراجع عن عملية الخصم (10 دقائق).'),
        findsOneWidget,
      );
    });

    testWidgets('already-refunded undo shows mapped Arabic message', (tester) async {
      final repository = _FakePosRepository()
        ..undoError = const PointsStoreRpcException(
          code: '23505',
          backendMessage: 'spend_already_refunded',
        );
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await _enterAmountAndScan(tester, '50');
      await _scanValidStudent(tester);
      await tester.tap(find.byKey(const Key('pos_confirm_spend')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_undo_receipt')));
      await tester.pumpAndSettle();

      expect(find.text('تم رد قيمة هذه العملية بالفعل.'), findsOneWidget);
    });

    testWidgets('refreshed history marks a refunded spend and hides undo', (
      tester,
    ) async {
      final now = DateTime.now();
      final repository = _FakePosRepository()
        ..history = [
          PosTransaction(
            transactionId: 'refund-1',
            transactionType: 'refund',
            points: 50,
            studentDisplayName: 'مينا فؤاد',
            note: null,
            createdAt: now,
            sourceId: 'spend-1',
            isRefunded: false,
          ),
          PosTransaction(
            transactionId: 'spend-1',
            transactionType: 'spend',
            points: 50,
            studentDisplayName: 'مينا فؤاد',
            note: null,
            createdAt: now.subtract(const Duration(minutes: 1)),
            isRefunded: true,
          ),
        ];
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await tester.tap(find.text('عملياتي الأخيرة'));
      await tester.pumpAndSettle();

      expect(repository.historyCalls, 1);
      expect(find.text('تم الاسترداد'), findsNWidgets(2));
      expect(find.text('التراجع عن الخصم'), findsNothing);
      expect(repository.undoCalls, 0);
    });

    testWidgets('recent history does not offer undo for an expired spend', (
      tester,
    ) async {
      final repository = _FakePosRepository()
        ..history = [
          PosTransaction(
            transactionId: 'expired-spend',
            transactionType: 'spend',
            points: 50,
            studentDisplayName: 'مينا فؤاد',
            note: null,
            createdAt: DateTime.now().subtract(const Duration(minutes: 11)),
          ),
        ];
      await _pumpPosPage(tester, repository: repository);
      await tester.pumpAndSettle();

      await tester.tap(find.text('عملياتي الأخيرة'));
      await tester.pumpAndSettle();

      expect(find.text('التراجع عن الخصم'), findsNothing);
    });

    testWidgets('offline blocks the complete POS screen', (tester) async {
      final repository = _FakePosRepository();
      await _pumpPosPage(tester, repository: repository, online: false);
      await tester.pumpAndSettle();

      expect(find.text('نقطة البيع تحتاج اتصالاً بالإنترنت'), findsOneWidget);
      expect(find.byKey(const Key('pos_continue_to_scan')), findsNothing);
      expect(find.byType(_FakeScanner), findsNothing);
      expect(repository.lookupCalls, 0);
      expect(repository.spendCalls, 0);
      expect(repository.undoCalls, 0);
    });
  });

  group('POS access guard', () {
    Future<bool> allowedFor(
      SessionIdentity? identity, {
      bool operatorActive = false,
      Object? operatorLookupError,
    }) async {
      final repository = _FakePosRepository()
        ..operatorActive = operatorActive
        ..operatorLookupError = operatorLookupError;
      final container = ProviderContainer(
        overrides: [
          pointsStorePosRepositoryProvider.overrideWithValue(repository),
          currentSessionIdentityProvider.overrideWith((ref) async => identity),
        ],
      );
      addTearDown(container.dispose);
      try {
        return await container.read(
          pointsStorePosAccessProvider(_serviceId).future,
        );
      } catch (_) {
        return false;
      }
    }

    ServantProfile profile(String role, {String serviceId = _serviceId}) =>
        ServantProfile(
          id: 'profile-$role',
          authUserId: 'auth-$role',
          serviceId: serviceId,
          name: 'خادم اختبار',
          role: role,
          accountStatus: 'active',
        );

    test('overall roles and active super admin are allowed', () async {
      expect(
        await allowedFor(ServantIdentity(profile('overall_leader'))),
        isTrue,
      );
      expect(
        await allowedFor(ServantIdentity(profile('overall_helper'))),
        isTrue,
      );
      expect(
        await allowedFor(
          const SuperAdminIdentity(
            SystemAdminProfile(
              id: 'admin',
              authUserId: 'admin-user',
              status: 'active',
            ),
          ),
        ),
        isTrue,
      );
    });

    test('active operator is allowed and revoked operator is denied', () async {
      expect(
        await allowedFor(
          ServantIdentity(profile('class_servant')),
          operatorActive: true,
        ),
        isTrue,
      );
      expect(
        await allowedFor(
          ServantIdentity(profile('class_servant')),
          operatorActive: false,
        ),
        isFalse,
      );
      expect(
        await allowedFor(
          ServantIdentity(profile('stage_leader')),
          operatorActive: true,
        ),
        isTrue,
      );
    });

    test('operator lookup failure fails closed', () async {
      expect(
        await allowedFor(
          ServantIdentity(profile('class_servant')),
          operatorLookupError: StateError('network failure'),
        ),
        isFalse,
      );
    });

    test('other roles, inactive servant and wrong service are denied', () async {
      for (final role in ['class_servant', 'class_leader', 'stage_leader']) {
        expect(
          await allowedFor(ServantIdentity(profile(role))),
          isFalse,
        );
      }
      expect(
        await allowedFor(
          ServantIdentity(profile('overall_leader').copyWith(
            accountStatus: 'inactive',
          )),
        ),
        isFalse,
      );
      expect(
        await allowedFor(
          ServantIdentity(profile('overall_leader', serviceId: 'service-2')),
        ),
        isFalse,
      );
      expect(await allowedFor(null), isFalse);
    });

    test('redirect helper fails closed', () {
      expect(pointsStorePosRedirectTarget(true), isNull);
      expect(pointsStorePosRedirectTarget(false), '/session');
    });
  });

  test('POS backend error codes map to Arabic without raw server text', () {
    final cases = <PointsStoreRpcException, String>{
      const PointsStoreRpcException(
        code: '42501',
        backendMessage: 'points_store_access_denied',
      ): 'انتهت صلاحية نقطة البيع لهذا الحساب أو لا تملك إذن تنفيذ هذه العملية. حدّث الصلاحيات وحاول مرة أخرى.',
      const PointsStoreRpcException(
        code: 'P0002',
        backendMessage: 'student_not_member_of_service',
      ): 'هذا التلميذ غير مسجل في هذه الخدمة.',
      const PointsStoreRpcException(
        code: 'P0002',
        backendMessage: 'student_not_active_member',
      ): 'اشتراك هذا التلميذ غير نشط في الخدمة.',
      const PointsStoreRpcException(
        code: 'P0002',
        backendMessage: 'open_points_season_not_found',
      ): 'لا توجد فترة نقاط مفتوحة حاليًا لهذه الخدمة.',
      const PointsStoreRpcException(
        code: 'P0002',
        backendMessage: 'spend_transaction_not_found',
      ): 'عملية الخصم المطلوبة غير موجودة.',
      const PointsStoreRpcException(
        code: 'P0002',
        backendMessage: 'student_membership_not_found',
      ): 'تعذر العثور على اشتراك التلميذ المرتبط بهذه العملية.',
      const PointsStoreRpcException(
        code: 'P0001',
        backendMessage: 'insufficient_points',
      ): 'الرصيد غير كافٍ لإتمام عملية الشراء.',
      const PointsStoreRpcException(
        code: '22023',
        backendMessage: 'invalid_points_amount',
      ): 'المبلغ يجب أن يكون من 1 إلى 1000 نقطة.',
      const PointsStoreRpcException(
        code: '22023',
        backendMessage: 'points_store_note_too_long',
      ): 'الملاحظة يجب ألا تتجاوز 200 حرف.',
      const PointsStoreRpcException(
        code: '22023',
        backendMessage: 'transaction_is_not_a_spend',
      ): 'لا يمكن التراجع إلا عن عملية خصم.',
      const PointsStoreRpcException(
        code: '22023',
        backendMessage: 'operation_id_required',
      ): 'تعذر إنشاء رقم العملية. أعد المحاولة.',
      const PointsStoreRpcException(
        code: '23505',
        backendMessage: 'operation_id_conflict',
      ): 'تعارض رقم العملية مع عملية أخرى. لا تحاول الخصم مرة أخرى قبل مراجعة «عملياتي الأخيرة».',
      const PointsStoreRpcException(
        code: '55000',
        backendMessage: 'pos_undo_window_expired',
      ): 'انتهت مهلة التراجع عن عملية الخصم (10 دقائق).',
      const PointsStoreRpcException(
        code: '23505',
        backendMessage: 'spend_already_refunded',
      ): 'تم رد قيمة هذه العملية بالفعل.',
      const PointsStoreRpcException(
        code: '23505',
        backendMessage: 'spend_already_refunded_or_operation_id_conflict',
      ): 'تم رد قيمة هذه العملية بالفعل أو تعارض رقم العملية. حدّث «عملياتي الأخيرة».',
      const PointsStoreRpcException(
        code: '42501',
        backendMessage: 'only_original_cashier_or_service_admin_can_undo',
      ): 'لا يمكنك التراجع عن عملية خصم نفذها خادم آخر.',
      const PointsStoreRpcException(
        code: '55000',
        backendMessage: 'spend_season_is_closed',
      ): 'لا يمكن التراجع عن العملية لأن فترة النقاط الخاصة بها أُغلقت.',
    };

    for (final entry in cases.entries) {
      final message = pointsStorePosErrorMessage(entry.key);
      expect(message, entry.value);
      expect(message, isNot(contains(entry.key.backendMessage!)));
    }
    expect(
      pointsStorePosErrorMessage(
        const PointsStoreRpcException(unknownOutcome: true),
      ),
      contains('عملياتي الأخيرة'),
    );
  });
}
