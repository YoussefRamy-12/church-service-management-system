import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/ui/app_ui.dart';
import '../../../core/network/connectivity_service.dart';
import '../domain/entities/pos_student.dart';
import '../domain/entities/pos_transaction.dart';
import '../domain/entities/pos_transaction_result.dart';
import '../domain/exceptions/points_store_rpc_exception.dart';
import '../domain/validation/pos_amount_validator.dart';
import 'points_store_pos_error_messages.dart';
import 'points_store_pos_providers.dart';
import 'points_store_qr_scanner.dart';

class PointsStorePosPage extends ConsumerStatefulWidget {
  const PointsStorePosPage({super.key, required this.serviceId});
  final String serviceId;

  @override
  ConsumerState<PointsStorePosPage> createState() => _PointsStorePosPageState();
}

enum _PosStep { amount, scan, confirm, receipt }

class _PointsStorePosPageState extends ConsumerState<PointsStorePosPage>
    with WidgetsBindingObserver {
  static const Duration _undoWindow = Duration(minutes: 10);
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _uuid = const Uuid();
  late final ConnectivityService _connectivity;
  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _countdownTimer;

  _PosStep _step = _PosStep.amount;
  bool _connectivityLoaded = false;
  bool _isOnline = false;
  bool _lookupBusy = false;
  bool _spendBusy = false;
  bool _undoBusy = false;
  bool _historyBusy = false;
  bool _historyLoaded = false;
  int _activeTabIndex = 0;
  bool _isRefunded = false;
  bool _spendOutcomeUnknown = false;
  String _amountInput = '';
  String? _studentId;
  PosStudent? _student;
  String? _lookupError;
  String? _invalidQrMessage;
  String? _spendError;
  String? _undoError;
  String? _historyError;
  String? _spendOperationId;
  String? _undoOperationId;
  int _scannerSession = 0;
  int _lookupGeneration = 0;
  int _historyGeneration = 0;
  int _receiptAmount = 0;
  DateTime _now = DateTime.now();
  PosTransactionResult? _receipt;
  PosTransactionResult? _refundReceipt;
  List<PosTransaction> _history = const [];
  final Set<String> _locallyRefundedSpendIds = {};
  final Map<String, String> _historyUndoOperationIds = {};
  final Set<String> _historyUndoBusyIds = {};

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  int? get _amount => PosAmountValidator.parse(_amountInput);
  bool get _amountValid => PosAmountValidator.isValid(_amountInput);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivity = ref.read(pointsStorePosConnectivityProvider);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _setConnectivity,
      onError: (_) => _setConnectivity(false),
    );
    Future.microtask(_readConnectivity);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readConnectivity();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    _countdownTimer?.cancel();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _readConnectivity() async {
    try {
      _setConnectivity(await _connectivity.isOnline);
    } catch (_) {
      _setConnectivity(false);
    }
  }

  void _setConnectivity(bool online) {
    if (!mounted) return;
    if (!online) {
      _lookupGeneration++;
      _historyGeneration++;
    }
    final shouldRefreshPendingStudent =
        online && _spendOperationId != null && _studentId != null &&
        _student == null;
    setState(() {
      _isOnline = online;
      _connectivityLoaded = true;
      if (!online) {
        _history = const [];
        _historyLoaded = false;
        _historyBusy = false;
        _lookupBusy = false;
        if (_spendOperationId == null) {
          _studentId = null;
          _student = null;
          if (_step == _PosStep.confirm) {
            _step = _PosStep.scan;
            _scannerSession++;
          }
        } else {
          // Keep only the identifiers required to retry this same idempotent
          // attempt. Student details and balances are never shown offline.
          _student = null;
        }
      }
    });
    if (shouldRefreshPendingStudent) _refreshPendingStudent();
    if (online && _activeTabIndex == 1) {
      _loadHistory();
    }
  }

  Future<void> _refreshPendingStudent() async {
    final studentId = _studentId;
    if (!_isOnline || studentId == null || _lookupBusy) {
      return;
    }
    final requestGeneration = ++_lookupGeneration;
    setState(() => _lookupBusy = true);
    try {
      final student = await ref.read(pointsStorePosRepositoryProvider)
          .lookupStudent(serviceId: widget.serviceId, studentId: studentId);
      if (!mounted || !_isOnline ||
          requestGeneration != _lookupGeneration) {
        return;
      }
      setState(() {
        _student = student;
        _lookupBusy = false;
        _step = _PosStep.confirm;
      });
    } catch (error) {
      if (!mounted || !_isOnline ||
          requestGeneration != _lookupGeneration) {
        return;
      }
      setState(() {
        _spendError = pointsStorePosErrorMessage(error);
        _lookupBusy = false;
      });
    }
  }

  void _setAmount(String value) {
    final normalized = PosAmountValidator.normalizeDigits(value);
    setState(() {
      _amountInput = normalized;
      _spendError = null;
    });
    if (_amountController.text != normalized) {
      _amountController.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    }
  }

  void _appendDigit(String digit) {
    if (_amountInput.length < 4) {
      _setAmount('$_amountInput$digit');
    }
  }

  void _removeDigit() {
    if (_amountInput.isNotEmpty) {
      _setAmount(_amountInput.substring(0, _amountInput.length - 1));
    }
  }

  void _continueToScan() {
    if (!_isOnline || !_amountValid) return;
    setState(() {
      _step = _PosStep.scan;
      _studentId = null;
      _student = null;
      _lookupError = null;
      _invalidQrMessage = null;
      _spendOperationId = null;
    });
  }

  Future<void> _onQrCode(String rawValue) async {
    if (!_isOnline || _lookupBusy || _studentId != null) return;
    final studentId = rawValue.trim();
    if (!_uuidPattern.hasMatch(studentId)) {
      setState(() {
        _invalidQrMessage = 'رمز البطاقة غير صالح. امسح بطاقة التلميذ مرة أخرى.';
      });
      return;
    }
    final requestGeneration = ++_lookupGeneration;
    setState(() {
      _lookupBusy = true;
      _lookupError = null;
      _invalidQrMessage = null;
    });
    try {
      final student = await ref.read(pointsStorePosRepositoryProvider)
          .lookupStudent(serviceId: widget.serviceId, studentId: studentId);
      if (!mounted || !_isOnline ||
          requestGeneration != _lookupGeneration) {
        return;
      }
      setState(() {
        _studentId = studentId;
        _student = student;
        _step = _PosStep.confirm;
        _lookupBusy = false;
      });
    } catch (error) {
      if (!mounted || !_isOnline ||
          requestGeneration != _lookupGeneration) {
        return;
      }
      setState(() {
        _lookupError = pointsStorePosErrorMessage(error);
        _lookupBusy = false;
      });
    }
  }

  void _rescan() {
    if (!_isOnline || _lookupBusy || _spendBusy || _spendOperationId != null) {
      return;
    }
    setState(() {
      _studentId = null;
      _student = null;
      _lookupError = null;
      _invalidQrMessage = null;
      _scannerSession++;
      _step = _PosStep.scan;
    });
  }

  void _changeAmount() {
    if (_spendBusy || _spendOperationId != null) return;
    setState(() {
      _studentId = null;
      _student = null;
      _step = _PosStep.amount;
    });
  }

  Future<void> _confirmSpend() async {
    final amount = _amount;
    final student = _student;
    final studentId = _studentId;
    final retryingSameAttempt = _spendOperationId != null;
    final previousOutcomeWasUncertain = _spendOutcomeUnknown;
    if (!_isOnline ||
        !_amountValid ||
        amount == null ||
        studentId == null ||
        _spendBusy ||
        (!retryingSameAttempt &&
            (student == null || student.balance < amount))) {
      return;
    }
    final operationId = _spendOperationId ?? _uuid.v4();
    _spendOperationId = operationId;
    setState(() {
      _spendBusy = true;
      _spendError = null;
    });
    try {
      final result = await ref.read(pointsStorePosRepositoryProvider)
          .spendPoints(
            serviceId: widget.serviceId,
            studentId: studentId,
            amount: amount,
            operationId: operationId,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );
      if (!mounted) return;
      _countdownTimer?.cancel();
      setState(() {
        _receipt = result;
        _receiptAmount = amount;
        _refundReceipt = null;
        _isRefunded = false;
        _studentId = null;
        _student = null;
        _lookupError = null;
        _spendError = null;
        _spendOperationId = null;
        _spendOutcomeUnknown = false;
        _spendBusy = false;
        _step = _PosStep.receipt;
        _now = DateTime.now();
      });
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
      _loadHistory();
    } catch (error) {
      if (!mounted) return;
      final reviewRequired = previousOutcomeWasUncertain ||
          (error is PointsStoreRpcException &&
              (error.unknownOutcome ||
                  (error.code == '23505' &&
                      (error.backendMessage ?? '').contains('operation_id_conflict'))));
      setState(() {
        _spendError = pointsStorePosErrorMessage(error);
        _spendOutcomeUnknown = reviewRequired;
        _spendBusy = false;
      });
      if (reviewRequired) _loadHistory();
    }
  }

  Future<void> _undoReceipt() async {
    final receipt = _receipt;
    if (!_isOnline ||
        receipt == null ||
        _undoBusy ||
        _isRefunded ||
        (_undoRemaining(receipt.createdAt) == Duration.zero &&
            _undoOperationId == null)) {
      return;
    }
    final retryingUncertainUndo = _undoOperationId != null;
    final operationId = _undoOperationId ?? _uuid.v4();
    _undoOperationId = operationId;
    setState(() {
      _undoBusy = true;
      _undoError = null;
    });
    try {
      final refund = await ref.read(pointsStorePosRepositoryProvider)
          .undoSpend(
            serviceId: widget.serviceId,
            spendTransactionId: receipt.transactionId,
            operationId: operationId,
          );
      if (!mounted) return;
      setState(() {
        _refundReceipt = refund;
        _isRefunded = true;
        _undoBusy = false;
        _undoOperationId = null;
        _undoError = null;
        _locallyRefundedSpendIds.add(receipt.transactionId);
      });
      _loadHistory();
    } catch (error) {
      if (!mounted) return;
      final unknown = error is PointsStoreRpcException && error.unknownOutcome;
      setState(() {
        _undoError = pointsStorePosErrorMessage(error);
        _undoBusy = false;
        if (!unknown && !retryingUncertainUndo) _undoOperationId = null;
      });
      _loadHistory();
    }
  }

  Future<void> _loadHistory() async {
    if (!_isOnline || _historyBusy) {
      return;
    }
    final requestGeneration = ++_historyGeneration;
    setState(() {
      _historyBusy = true;
      _historyError = null;
    });
    try {
      final rows = await ref.read(pointsStorePosRepositoryProvider)
          .getMyTransactions(serviceId: widget.serviceId, limit: 50);
      if (!mounted || !_isOnline ||
          requestGeneration != _historyGeneration) {
        return;
      }
      final receiptId = _receipt?.transactionId;
      final refundSourceIds = rows
          .where((row) => row.isRefund && row.sourceId != null)
          .map((row) => row.sourceId!)
          .toSet();
      final receiptIsRefunded = receiptId != null &&
          (rows.any(
                (row) => row.transactionId == receiptId && row.isRefunded,
              ) ||
              refundSourceIds.contains(receiptId));
      setState(() {
        _history = rows;
        _historyLoaded = true;
        _historyBusy = false;
        _now = DateTime.now();
        _locallyRefundedSpendIds.clear();
        if (receiptIsRefunded) _isRefunded = true;
      });
    } catch (error) {
      if (!mounted || requestGeneration != _historyGeneration) {
        return;
      }
      setState(() {
        _history = const [];
        _historyLoaded = false;
        _historyError = pointsStorePosErrorMessage(error);
        _historyBusy = false;
      });
    }
  }

  Future<void> _undoHistorySpend(PosTransaction transaction) async {
    final spendId = transaction.transactionId;
    if (!_isOnline ||
        !transaction.isSpend ||
        transaction.isRefunded ||
        _historyUndoBusyIds.contains(spendId) ||
        _locallyRefundedSpendIds.contains(spendId)) {
      return;
    }
    final retryingUncertainUndo =
        _historyUndoOperationIds.containsKey(spendId);
    final operationId = _historyUndoOperationIds.putIfAbsent(spendId, _uuid.v4);
    setState(() => _historyUndoBusyIds.add(spendId));
    try {
      final refund = await ref.read(pointsStorePosRepositoryProvider)
          .undoSpend(
            serviceId: widget.serviceId,
            spendTransactionId: spendId,
            operationId: operationId,
          );
      if (!mounted) return;
      setState(() {
        _locallyRefundedSpendIds.add(spendId);
        _historyUndoOperationIds.remove(spendId);
        _historyUndoBusyIds.remove(spendId);
      });
      await _loadHistory();
      if (mounted) {
        final refundedPoints = transaction.points.toString();
        final newBalance = refund.newBalance.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم رد $refundedPoints نقطة. الرصيد الجديد $newBalance نقطة.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      final unknown = error is PointsStoreRpcException && error.unknownOutcome;
      setState(() {
        _historyUndoBusyIds.remove(spendId);
        if (!unknown && !retryingUncertainUndo) {
          _historyUndoOperationIds.remove(spendId);
        }
      });
      await _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(pointsStorePosErrorMessage(error))),
        );
      }
    }
  }

  void _startNewSale() {
    if (_spendBusy ||
        _undoBusy ||
        _spendOutcomeUnknown ||
        _undoOperationId != null) {
      return;
    }
    _countdownTimer?.cancel();
    _noteController.clear();
    setState(() {
      _amountInput = '';
      _amountController.clear();
      _studentId = null;
      _student = null;
      _lookupError = null;
      _invalidQrMessage = null;
      _spendError = null;
      _undoError = null;
      _spendOperationId = null;
      _undoOperationId = null;
      _receipt = null;
      _refundReceipt = null;
      _receiptAmount = 0;
      _isRefunded = false;
      _spendOutcomeUnknown = false;
      _step = _PosStep.amount;
    });
  }

  Duration _undoRemaining(DateTime createdAt) {
    final remaining = createdAt.add(_undoWindow).difference(_now);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes.toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _formatTime(DateTime value) {
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatMediumDate(value);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
    );
    return '$date - $time';
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(pointsStorePosAccessProvider(widget.serviceId));
    if (access.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (access.hasError || access.value != true) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'لا تملك صلاحية استخدام نقطة البيع',
          message: 'هذا القسم متاح لأمناء الخدمة والخدام المصرح لهم فقط.',
        ),
      );
    }
    if (!_connectivityLoaded || !_isOnline) {
      return Scaffold(
        appBar: AppBar(title: const Text('نقطة البيع')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'نقطة البيع تحتاج اتصالاً بالإنترنت',
              key: Key('pos_offline_message'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final scannerBuilder = ref.watch(pointsStoreQrScannerBuilderProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('نقطة البيع'),
          bottom: TabBar(
            onTap: (index) {
              _activeTabIndex = index;
              if (index == 1) _loadHistory();
            },
            tabs: const [
              Tab(text: 'عملية بيع'),
              Tab(text: 'عملياتي الأخيرة'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildSaleTab(scannerBuilder),
            _buildHistoryTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildSaleTab(PointsStoreQrScannerBuilder scannerBuilder) {
    return AppContent(
      child: switch (_step) {
        _PosStep.amount => _buildAmountStep(),
        _PosStep.scan => _buildScanStep(scannerBuilder),
        _PosStep.confirm => _buildConfirmStep(),
        _PosStep.receipt => _buildReceiptStep(),
      },
    );
  }

  Widget _buildAmountStep() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          'أدخل قيمة الخصم أولاً',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'الحد الأقصى للعملية الواحدة 1000 نقطة.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('pos_amount_input'),
          controller: _amountController,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 4,
          style: Theme.of(context).textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
          decoration: InputDecoration(
            labelText: 'عدد النقاط',
            hintText: '٠',
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          onChanged: (value) {
            final normalized = PosAmountValidator.normalizeDigits(value);
            setState(() {
              _amountInput = normalized;
              _spendError = null;
            });
            if (normalized != value) {
              _amountController.value = TextEditingValue(
                text: normalized,
                selection: TextSelection.collapsed(offset: normalized.length),
              );
            }
          },
        ),
        if (_amountInput.isNotEmpty && !_amountValid)
          Text(
            'أدخل مبلغًا صحيحًا من 1 إلى 1000 نقطة.',
            style: TextStyle(color: scheme.error),
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.8,
            children: [
              for (final key in const ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                _keypadButton(key, () => _appendDigit(key)),
              _keypadButton('مسح', () => _setAmount('')),
              _keypadButton('0', () => _appendDigit('0')),
              _keypadButton('⌫', _removeDigit),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _noteController,
          maxLength: 200,
          maxLines: 1,
          decoration: const InputDecoration(
            labelText: 'ملاحظة (اختياري)',
            hintText: 'مثال: شراء أدوات',
            prefixIcon: Icon(Icons.edit_note_rounded),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('pos_continue_to_scan'),
          onPressed: _amountValid ? _continueToScan : null,
          child: const Text('متابعة'),
        ),
      ],
    );
  }

  Widget _keypadButton(String label, VoidCallback onPressed) => OutlinedButton(
        key: Key('pos_key_$label'),
        onPressed: _isOnline ? onPressed : null,
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      );

  Widget _buildScanStep(PointsStoreQrScannerBuilder scannerBuilder) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          'امسح بطاقة التلميذ',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        const Text(
          'وجّه الكاميرا إلى رمز QR الموجود على البطاقة.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: scannerBuilder(
              onCode: _onQrCode,
              key: ValueKey(_scannerSession),
            ),
          ),
        ),
        if (_lookupBusy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
          const Text('جاري التحقق من بيانات التلميذ...'),
        ],
        if (_invalidQrMessage != null || _lookupError != null) ...[
          const SizedBox(height: 12),
          Text(
            _invalidQrMessage ?? _lookupError!,
            key: const Key('pos_scan_error'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          OutlinedButton(
            onPressed: _rescan,
            child: const Text('إعادة المسح'),
          ),
        ],
        TextButton(
          onPressed: _lookupBusy ? null : _changeAmount,
          child: const Text('تغيير المبلغ'),
        ),
      ],
    );
  }

  Widget _buildConfirmStep() {
    final student = _student;
    if (student == null) {
      if (_spendOperationId != null) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.sync_problem_rounded, size: 52),
            const SizedBox(height: 12),
            const Text(
              'تعذر تحديث بيانات التلميذ بعد انقطاع الاتصال.',
              textAlign: TextAlign.center,
            ),
            if (_spendError != null)
              Text(
                _spendError!,
                key: const Key('pos_spend_error'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('pos_retry_spend'),
              onPressed: _spendBusy || !_isOnline ? null : _confirmSpend,
              child: const Text('إعادة المحاولة'),
            ),
            const Text(
              'يمكنك مراجعة تبويب «عملياتي الأخيرة» للتأكد من نتيجة العملية قبل أي خصم جديد.',
              textAlign: TextAlign.center,
            ),
          ],
        );
      }
      return const EmptyState(
        icon: Icons.person_search_outlined,
        title: 'لم يتم تحميل بيانات التلميذ',
        message: 'أعد مسح البطاقة للمتابعة.',
      );
    }
    final amount = _amount ?? 0;
    final insufficient =
        _spendOperationId == null && student.balance < amount;
    final inactive = !student.isActiveMember;
    final balanceText = student.balance.toString();
    final amountText = amount.toString();
    final balanceAfterText = (student.balance - amount).toString();
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'مراجعة عملية الخصم',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _detailRow('اسم التلميذ', student.displayName),
              _detailRow('الفصل', student.className ?? 'غير محدد'),
              _detailRow('حالة الاشتراك', student.isActiveMember ? 'نشط' : 'غير نشط'),
              _detailRow('الرصيد الحالي', '$balanceText نقطة'),
              const Divider(height: 28),
              _detailRow('المبلغ المطلوب خصمه', '$amountText نقطة'),
              _detailRow(
                'الرصيد بعد الخصم',
                insufficient ? 'غير متاح — الرصيد غير كافٍ' : '$balanceAfterText نقطة',
                emphasize: true,
              ),
              if (inactive || insufficient) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    inactive ? 'اشتراك هذا التلميذ غير نشط.' : 'الرصيد غير كافٍ',
                    key: const Key('pos_insufficient_balance'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_lookupBusy) const LinearProgressIndicator(),
        if (_spendError != null) ...[
          const SizedBox(height: 12),
          Text(
            _spendError!,
            key: const Key('pos_spend_error'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.error),
          ),
          FilledButton.tonal(
            key: const Key('pos_retry_spend'),
            onPressed: _spendBusy ? null : _confirmSpend,
            child: const Text('إعادة المحاولة'),
          ),
          if (_spendOutcomeUnknown)
            const Text(
              'إذا ظلت النتيجة غير مؤكدة، راجع «عملياتي الأخيرة» قبل محاولة خصم جديد.',
              textAlign: TextAlign.center,
            ),
          if (!_spendOutcomeUnknown)
            TextButton(
              onPressed: _startNewSale,
              child: const Text('بدء عملية جديدة'),
            ),
        ],
        const SizedBox(height: 18),
        FilledButton(
          key: const Key('pos_confirm_spend'),
          onPressed: !inactive && !insufficient && !_spendBusy && !_lookupBusy && _isOnline
              ? _confirmSpend
              : null,
          child: _spendBusy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('تأكيد الخصم'),
        ),
        OutlinedButton(
          onPressed: _spendBusy || _spendOperationId != null ? null : _rescan,
          child: const Text('إعادة المسح'),
        ),
        TextButton(
          onPressed: _spendBusy || _spendOperationId != null
              ? null
              : _changeAmount,
          child: const Text('تغيير المبلغ'),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value, {bool emphasize = false}) {
    final style = emphasize
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
            )
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: style)),
        ],
      ),
    );
  }

  Widget _buildReceiptStep() {
    final receipt = _receipt;
    if (receipt == null) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'لا توجد عملية مكتملة',
      );
    }
    final remaining = _undoRemaining(receipt.createdAt);
    final refund = _refundReceipt;
    final remainingText = _formatDuration(remaining);
    final balanceAfterSale =
        (refund?.newBalance ?? receipt.newBalance).toString();
    final receiptTime = _formatTime(refund?.createdAt ?? receipt.createdAt);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 12),
        Icon(
          _isRefunded ? Icons.assignment_returned_outlined : Icons.check_circle_outline_rounded,
          size: 64,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          _isRefunded ? 'تم رد النقاط بنجاح' : 'تم الخصم بنجاح',
          style: Theme.of(context).textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _detailRow('اسم التلميذ', receipt.studentDisplayName),
              _detailRow(
                _isRefunded ? 'النقاط المستردة' : 'النقاط المخصومة',
                '$_receiptAmount نقطة',
              ),
              _detailRow(
                'الرصيد بعد العملية',
                '$balanceAfterSale نقطة',
                emphasize: true,
              ),
              _detailRow(
                'وقت العملية',
                receiptTime,
              ),
              if (_isRefunded) _detailRow('حالة العملية', 'تم رد المبلغ'),
            ],
          ),
        ),
        if (!_isRefunded) ...[
          const SizedBox(height: 14),
          Text(
            remaining == Duration.zero
                ? 'انتهت مهلة التراجع المعتادة (10 دقائق).'
                : 'الوقت المتبقي للتراجع: $remainingText',
            key: const Key('pos_undo_countdown'),
            textAlign: TextAlign.center,
          ),
          if (_undoError != null)
            Text(
              _undoError!,
              key: const Key('pos_undo_error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (remaining > Duration.zero || _undoOperationId != null)
            FilledButton.tonal(
              key: const Key('pos_undo_receipt'),
              onPressed: _isOnline && !_undoBusy ? _undoReceipt : null,
              child: _undoBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _undoOperationId == null
                          ? 'التراجع عن الخصم'
                          : 'إعادة المحاولة',
                    ),
            ),
        ],
        FilledButton(
          key: const Key('pos_new_sale'),
          onPressed: _isOnline &&
                  !_undoBusy &&
                  !_spendOutcomeUnknown &&
                  _undoOperationId == null
              ? _startNewSale
              : null,
          child: const Text('عملية بيع جديدة'),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    if (_historyBusy && !_historyLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_historyError != null && !_historyLoaded) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'تعذر تحميل عملياتك',
        message: _historyError,
        action: FilledButton(
          onPressed: _loadHistory,
          child: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (_history.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          children: const [
            SizedBox(height: 100),
            EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'لا توجد عمليات أخيرة',
              message: 'ستظهر هنا عمليات الخصم والاسترداد التي نفذتها.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _history.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return AppCard(
              child: Text(
                'يعرض السجل عملياتك أنت فقط. تُحدَّث حالة الخصم الأصلي من سجل الاسترداد المحفوظ على الخادم.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          }
          final transaction = _history[index - 1];
          final locallyRefunded = _locallyRefundedSpendIds.contains(transaction.transactionId);
          final refundSourceIds = _history
              .where((row) => row.isRefund && row.sourceId != null)
              .map((row) => row.sourceId!)
              .toSet();
          final isRefunded = transaction.isRefunded ||
              locallyRefunded ||
              refundSourceIds.contains(transaction.transactionId);
          final status = transaction.isRefund || isRefunded
              ? 'تم الاسترداد'
              : 'تم الخصم';
          final withinUndoWindow =
              _now.difference(transaction.createdAt) < _undoWindow;
          final canUndo = transaction.isSpend &&
              !isRefunded &&
              (withinUndoWindow ||
                  _historyUndoOperationIds.containsKey(transaction.transactionId));
          final busy = _historyUndoBusyIds.contains(transaction.transactionId);
          final pointsText = transaction.points.toString();
          final signedPoints = transaction.isRefund
              ? '+$pointsText'
              : '-$pointsText';
          return AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        transaction.studentDisplayName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      signedPoints,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: transaction.isRefund
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: Text(_formatTime(transaction.createdAt))),
                    Text(status),
                  ],
                ),
                if (canUndo)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _isOnline && !busy
                          ? () => _undoHistorySpend(transaction)
                          : null,
                      child: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _historyUndoOperationIds.containsKey(
                                transaction.transactionId,
                              )
                                  ? 'إعادة المحاولة'
                                  : 'التراجع عن الخصم',
                            ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
