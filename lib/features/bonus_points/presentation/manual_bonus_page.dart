import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/ui/app_ui.dart';
import '../../../core/tour/tour.dart';
import '../domain/manual_bonus_exception.dart';
import '../domain/manual_bonus_models.dart';
import 'manual_bonus_error_messages.dart';
import 'manual_bonus_providers.dart';
import 'tours/bonus_points_tours.dart';

class ManualBonusPage extends ConsumerStatefulWidget {
  const ManualBonusPage({
    super.key,
    required this.serviceId,
    this.initialStudentId,
  });

  final String serviceId;
  final String? initialStudentId;

  @override
  ConsumerState<ManualBonusPage> createState() => _ManualBonusPageState();
}

class _ManualBonusPageState extends ConsumerState<ManualBonusPage> {
  final _searchController = TextEditingController();
  final _pointsController = TextEditingController();
  final _reasonController = TextEditingController();
  final _maxPointsController = TextEditingController();
  final _uuid = const Uuid();

  ManualBonusStudent? _selectedStudent;
  String _searchQuery = '';
  bool _awardBusy = false;
  bool _settingsBusy = false;
  String? _awardOperationId;
  List<String> _draftRoles = const [];
  bool _settingsDraftInitialized = false;
  bool _initialStudentResolved = false;

  static const _roleLabels = <String, String>{
    'overall_leader': 'أمين الخدمة',
    'overall_helper': 'مساعد أمين الخدمة',
    'stage_leader': 'أمين المرحلة',
    'class_leader': 'أمين الفصل',
    'class_servant': 'خادم الفصل',
  };

  @override
  void initState() {
    super.initState();
    if (widget.initialStudentId != null) {
      Future.microtask(_resolveInitialStudent);
    }
  }

  Future<void> _resolveInitialStudent() async {
    if (_initialStudentResolved) return;
    _initialStudentResolved = true;
    try {
      final access = await ref.read(
        manualBonusAccessProvider(widget.serviceId).future,
      );
      if (!access.canOpen) return;
      final students = await ref.read(
        manualBonusStudentsProvider(widget.serviceId).future,
      );
      final match = students.where(
        (item) =>
            item.id == widget.initialStudentId &&
            item.membershipStatus == 'active',
      );
      if (match.isNotEmpty && mounted) {
        setState(() {
          _selectedStudent = match.first;
          _searchController.text = match.first.name;
          _searchQuery = match.first.name;
        });
      }
    } catch (_) {
      // The provider below displays the online directory failure state.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _pointsController.dispose();
    _reasonController.dispose();
    _maxPointsController.dispose();
    super.dispose();
  }

  Future<void> _submitAward({
    required ManualBonusSettings settings,
    required bool canAward,
  }) async {
    final student = _selectedStudent;
    final points = int.tryParse(_pointsController.text.trim());
    final reason = _reasonController.text.trim();
    if (_awardBusy || !canAward || student == null) return;
    if (points == null || points < 1 || points > settings.maxBonusPoints) {
      _showMessage('عدد النقاط يجب أن يكون من 1 إلى ${settings.maxBonusPoints}.');
      return;
    }
    if (reason.isEmpty || reason.length > 200) {
      _showMessage('سبب المكافأة مطلوب ويجب ألا يتجاوز 200 حرف.');
      return;
    }

    final operationId = _awardOperationId ?? _uuid.v4();
    _awardOperationId = operationId;
    setState(() => _awardBusy = true);
    try {
      final result = await ref.read(manualBonusRepositoryProvider).award(
            serviceId: widget.serviceId,
            studentId: student.id,
            points: points,
            reason: reason,
            operationId: operationId,
          );
      if (!mounted) return;
      _awardOperationId = null;
      _pointsController.clear();
      _reasonController.clear();
      ref.invalidate(
        manualBonusHistoryProvider((
          serviceId: widget.serviceId,
          studentId: student.id,
        )),
      );
      _showMessage('تم تسجيل المكافأة لـ ${result.studentDisplayName}. الرصيد الحالي: ${result.newTotal} نقطة.');
    } catch (error) {
      if (!mounted) return;
      if (error is! ManualBonusException || !error.unknownOutcome) {
        _awardOperationId = null;
      }
      _showMessage(manualBonusErrorMessage(error));
    } finally {
      if (mounted) setState(() => _awardBusy = false);
    }
  }

  Future<void> _reverse(ManualBonusHistoryEntry entry) async {
    final reason = await _requestReversalReason();
    if (reason == null || !mounted) return;
    setState(() => _awardBusy = true);
    try {
      final result = await ref.read(manualBonusRepositoryProvider).reverse(
            serviceId: widget.serviceId,
            transactionId: entry.transactionId,
            operationId: _uuid.v4(),
            reason: reason,
          );
      if (!mounted) return;
      final student = _selectedStudent;
      if (student != null) {
        ref.invalidate(
          manualBonusHistoryProvider((
            serviceId: widget.serviceId,
            studentId: student.id,
          )),
        );
      }
      _showMessage('تم عكس المكافأة. الرصيد الحالي: ${result.newTotal} نقطة.');
    } catch (error) {
      if (mounted) _showMessage(manualBonusErrorMessage(error));
    } finally {
      if (mounted) setState(() => _awardBusy = false);
    }
  }

  Future<String?> _requestReversalReason() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('عكس المكافأة'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              maxLength: 200,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'سبب عكس المكافأة',
                hintText: 'اكتب سبب العكس',
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return 'سبب العكس مطلوب.';
                if (text.length > 200) return 'الحد الأقصى 200 حرف.';
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, controller.text.trim());
                }
              },
              child: const Text('تأكيد العكس'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _saveSettings() async {
    final maximum = int.tryParse(_maxPointsController.text.trim());
    if (_settingsBusy) return;
    if (maximum == null || maximum < 0 || maximum > 1000) {
      _showMessage('الحد الأقصى يجب أن يكون بين صفر و1000 نقطة.');
      return;
    }
    setState(() => _settingsBusy = true);
    try {
      await ref.read(manualBonusRepositoryProvider).setSettings(
            serviceId: widget.serviceId,
            bonusRoles: _draftRoles,
            maxBonusPoints: maximum,
          );
      ref.invalidate(manualBonusSettingsProvider(widget.serviceId));
      if (!mounted) return;
      _showMessage('تم حفظ إعدادات نقاط المكافآت.');
    } catch (error) {
      if (mounted) _showMessage(manualBonusErrorMessage(error));
    } finally {
      if (mounted) setState(() => _settingsBusy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accessState = ref.watch(manualBonusAccessProvider(widget.serviceId));
    final canLoadServiceData =
        accessState.hasValue && accessState.value?.canOpen == true;
    final settingsState = canLoadServiceData
        ? ref.watch(manualBonusSettingsProvider(widget.serviceId))
        : null;
    final studentsState = canLoadServiceData
        ? ref.watch(manualBonusStudentsProvider(widget.serviceId))
        : null;
    final access = accessState.value;
    final isSuperAdmin = access?.isSuperAdmin ?? false;
    final role = access?.role;
    final canManage = access?.canManage ?? false;
    final canReverse = access?.canReverse ?? false;
    final settings = settingsState?.hasValue == true ? settingsState!.value : null;

    if (settings != null && !_settingsDraftInitialized) {
      _settingsDraftInitialized = true;
      _draftRoles = [...settings.bonusRoles];
      _maxPointsController.text = settings.maxBonusPoints.toString();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('مكافآت إضافية'),
        leading: IconButton(
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/service/${widget.serviceId}/dashboard');
            }
          },
        ),
      ),
      body: accessState.isLoading
          ? const LoadingView(message: 'جاري التحقق من صلاحية الوصول...')
          : accessState.hasError
              ? EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'تعذر التحقق من الصلاحية',
                  message: manualBonusErrorMessage(accessState.error!),
                )
              : accessState.value?.moduleEnabled == false
                  ? const EmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'الوحدة غير مفعّلة',
                      message: 'وحدة نقاط المكافآت غير مفعّلة في هذه الخدمة. اطلب من مسؤول النظام تفعيلها.',
                    )
                  : accessState.value?.canOpen != true
                      ? const EmptyState(
                          icon: Icons.lock_outline_rounded,
                          title: 'غير مصرح بالدخول',
                          message: 'لا يملك حسابك صلاحية استخدام نقاط المكافآت في هذه الخدمة.',
                        )
                      : settingsState == null || studentsState == null
                          ? const LoadingView(message: 'جاري التحقق من صلاحية الوصول...')
                          : settingsState.isLoading || studentsState.isLoading
                              ? const LoadingView(message: 'جاري تحميل بيانات المكافآت والتلاميذ...')
                              : settingsState.hasError || studentsState.hasError
                                  ? EmptyState(
                                      icon: Icons.cloud_off_rounded,
                                      title: 'تعذر تحميل البيانات',
                                      message: settingsState.hasError
                                          ? manualBonusErrorMessage(settingsState.error!)
                                          : 'تحتاج شاشة المكافآت إلى اتصال بالإنترنت. تحقق من الاتصال ثم أعد المحاولة.',
                                      action: OutlinedButton.icon(
                                        onPressed: () {
                                          ref.invalidate(manualBonusSettingsProvider(widget.serviceId));
                                          ref.invalidate(manualBonusStudentsProvider(widget.serviceId));
                                          ref.invalidate(manualBonusAccessProvider(widget.serviceId));
                                        },
                                        icon: const Icon(Icons.refresh),
                                        label: const Text('إعادة المحاولة'),
                                      ),
                                    )
                                  : _buildContent(
                                      settings: settings!,
                                      students: studentsState.value ?? const [],
                                      canManage: canManage,
                                      canReverse: canReverse,
                                      role: role,
                                      isSuperAdmin: isSuperAdmin,
                                    ),
    );
  }

  Widget _buildContent({
    required ManualBonusSettings settings,
    required List<ManualBonusStudent> students,
    required bool canManage,
    required bool canReverse,
    required String? role,
    required bool isSuperAdmin,
  }) {
    final activeStudents = students
        .where((student) => student.membershipStatus == 'active')
        .toList(growable: false);
    final normalizedRole = role;
    final canAward = isSuperAdmin || settings.bonusRoles.contains(normalizedRole);
    final matchingStudents = activeStudents.where((student) {
      final query = _searchQuery.trim().toLowerCase();
      return query.isEmpty || student.name.toLowerCase().contains(query);
    }).take(20).toList(growable: false);
    final historyKey = _selectedStudent == null
        ? null
        : (
            serviceId: widget.serviceId,
            studentId: _selectedStudent!.id,
          );
    final historyState = historyKey == null
        ? null
        : ref.watch(manualBonusHistoryProvider(historyKey));

    return ListView(
      key: const Key('manual_bonus_page_scroll_view'),
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('هذه الشاشة تعمل بالاتصال بالإنترنت فقط، ولا تحفظ عمليات المكافآت دون اتصال.'),
                const SizedBox(height: 8),
                Text('اختيار التلميذ', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                TourTarget(
                  id: BonusPointsTourIds.studentSearch,
                  child: TextField(
                    key: const Key('manual_bonus_student_search'),
                    controller: _searchController,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: 'ابحث باسم التلميذ',
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح البحث',
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _selectedStudent = null;
                                });
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: (value) => setState(() {
                      _searchQuery = value;
                      _selectedStudent = null;
                    }),
                  ),
                ),
                if (_selectedStudent != null) ...[
                  const SizedBox(height: 10),
                  ListTile(
                    key: const Key('manual_bonus_selected_student'),
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(_selectedStudent!.name),
                    subtitle: const Text('تم اختيار التلميذ'),
                    trailing: IconButton(
                      tooltip: 'تغيير التلميذ',
                      onPressed: () => setState(() {
                        _selectedStudent = null;
                        _searchController.clear();
                        _searchQuery = '';
                      }),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ] else if (_searchQuery.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final student in matchingStudents)
                    ListTile(
                      key: Key('manual_bonus_student_${student.id}'),
                      dense: true,
                      leading: CircleAvatar(
                        child: Text(student.name.isEmpty ? '؟' : student.name.characters.first),
                      ),
                      title: Text(student.name),
                      subtitle: Text(student.grade ?? ''),
                      onTap: () => setState(() {
                        _selectedStudent = student;
                        _searchController.text = student.name;
                        _searchQuery = student.name;
                      }),
                    ),
                  if (matchingStudents.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('لا توجد نتائج مطابقة.'),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (_selectedStudent != null) ...[
          const SizedBox(height: 12),
          TourTarget(
            id: BonusPointsTourIds.awardForm,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تسجيل مكافأة إضافية', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text('الحد الأقصى لكل مكافأة: ${settings.maxBonusPoints} نقطة.'),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('manual_bonus_points'),
                      controller: _pointsController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'عدد النقاط',
                        suffixText: 'نقطة',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('manual_bonus_reason'),
                      controller: _reasonController,
                      maxLength: 200,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'سبب المكافأة',
                        hintText: 'اكتب سبب منح المكافأة',
                      ),
                    ),
                    if (!canAward)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text('دورك غير موجود ضمن الأدوار المسموح لها بتسجيل المكافآت.'),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('manual_bonus_submit'),
                        onPressed: !canAward || _awardBusy || settings.maxBonusPoints == 0
                            ? null
                            : () => _submitAward(settings: settings, canAward: canAward),
                        icon: _awardBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.stars_rounded),
                        label: Text(_awardBusy ? 'جاري التسجيل...' : 'تسجيل المكافأة'),
                      ),
                    ),
                    if (settings.maxBonusPoints == 0)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('لم يحدد مسؤول الخدمة حدًا أقصى للمكافأة بعد.'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TourTarget(
            id: BonusPointsTourIds.history,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('سجل المكافآت', style: Theme.of(context).textTheme.titleMedium),
                        ),
                        if (historyState?.isLoading == true)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    if (historyState == null || historyState.isLoading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('جاري تحميل سجل المكافآت...'),
                      )
                    else if (historyState.hasError)
                      Text(manualBonusErrorMessage(historyState.error!))
                    else ...[
                      Text('الرصيد الحالي في الموسم المفتوح: ${historyState.value!.currentTotal} نقطة.'),
                      const SizedBox(height: 8),
                      if (historyState.value!.transactions.isEmpty)
                        const Text('لا توجد مكافآت مسجلة لهذا التلميذ.')
                      else
                        for (final entry in historyState.value!.transactions)
                          _historyEntry(entry, canReverse: canReverse),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        if (canManage) ...[
          const SizedBox(height: 12),
          TourTarget(
            id: BonusPointsTourIds.settings,
            child: _settingsCard(),
          ),
        ],
      ],
    );
  }

  Widget _historyEntry(
    ManualBonusHistoryEntry entry, {
    required bool canReverse,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '+${entry.points} نقطة',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (entry.isReversed)
                  const Chip(label: Text('تم العكس'))
                else if (canReverse)
                  TextButton(
                    key: Key('manual_bonus_reverse_${entry.transactionId}'),
                    onPressed: _awardBusy ? null : () => _reverse(entry),
                    child: const Text('عكس المكافأة'),
                  ),
              ],
            ),
            Text(entry.reason),
            const SizedBox(height: 4),
            Text(
              '${entry.awarderName} • ${entry.createdAt.toLocal()}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('إعدادات نقاط المكافآت', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text('حدد الأدوار المسموح لها بتسجيل مكافأة إضافية والحد الأقصى لكل مرة.'),
            const SizedBox(height: 8),
            for (final role in _roleLabels.entries)
              CheckboxListTile(
                key: Key('manual_bonus_role_${role.key}'),
                contentPadding: EdgeInsets.zero,
                title: Text(role.value),
                value: _draftRoles.contains(role.key),
                onChanged: _settingsBusy
                    ? null
                    : (checked) => setState(() {
                        final next = [..._draftRoles];
                        if (checked == true && !next.contains(role.key)) {
                          next.add(role.key);
                        } else if (checked != true) {
                          next.remove(role.key);
                        }
                        _draftRoles = next;
                      }),
              ),
            TextField(
              key: const Key('manual_bonus_maximum'),
              controller: _maxPointsController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'الحد الأقصى لكل مكافأة',
                suffixText: 'نقطة',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('manual_bonus_save_settings'),
                onPressed: _settingsBusy ? null : _saveSettings,
                child: Text(_settingsBusy ? 'جاري الحفظ...' : 'حفظ الإعدادات'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
