import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/ui/app_ui.dart';
import '../domain/entities/points_analytics.dart';
import '../domain/entities/season_reset_result.dart';
import '../domain/exceptions/points_season_reset_exception.dart';
import 'points_analytics_providers.dart';
import 'points_season_reset_error_messages.dart';
import 'season_reset_providers.dart';

class PointsSeasonResetPage extends ConsumerStatefulWidget {
  const PointsSeasonResetPage({super.key, required this.serviceId});
  final String serviceId;

  @override
  ConsumerState<PointsSeasonResetPage> createState() => _PointsSeasonResetPageState();
}

class _PointsSeasonResetPageState extends ConsumerState<PointsSeasonResetPage> {
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  StreamSubscription<bool>? _connectivitySubscription;
  String? _serviceName;
  List<PointsAnalyticsSeason> _seasons = const [];
  PointsAnalyticsResult? _balance;
  SeasonResetResult? _result;
  DateTime? _newSeasonStartedAt;
  String? _error;
  bool _online = false;
  bool _connectionChecked = false;
  bool _loading = true;
  bool _saving = false;
  bool _loadStarted = false;

  bool get _canSubmit => _online && _connectionChecked && !_loading && !_saving &&
      _serviceName != null &&
      _nameController.text.trim().isNotEmpty && _passwordController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = ref.read(pointsAnalyticsConnectivityProvider)
        .onConnectivityChanged.listen(_connectivityChanged);
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connectivityChanged(bool online) async {
    if (!mounted || online == _online) return;
    setState(() {
      _online = online;
      _connectionChecked = true;
      _error = online ? null : 'هذه الشاشة تحتاج اتصالاً بالإنترنت';
    });
    if (online && _loadStarted) await _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final online = await ref.read(pointsAnalyticsConnectivityProvider).isOnline;
      if (!mounted) return;
      setState(() { _online = online; _connectionChecked = true; });
      if (!online) throw const PointsSeasonResetOfflineException();
      final values = await Future.wait<Object>([
        ref.read(pointsSeasonResetServiceNameProvider(widget.serviceId).future),
        ref.read(pointsAnalyticsSeasonsProvider(widget.serviceId).future),
        ref.read(pointsAnalyticsCurrentBalanceProvider(widget.serviceId).future),
      ]);
      if (!mounted) return;
      setState(() {
        _serviceName = values[0] as String;
        _seasons = values[1] as List<PointsAnalyticsSeason>;
        _balance = values[2] as PointsAnalyticsResult;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = pointsSeasonResetErrorMessage(error); _loading = false; });
    }
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded,
            color: Theme.of(dialogContext).colorScheme.error, size: 32),
        title: const Text('تأكيد إعادة تعيين الموسم'),
        content: Text(
          'سيتم تصفير أرصدة جميع الطلاب في خدمة «$_serviceName» وبدء موسم جديد. '
          'سجل الحركات سيظل محفوظًا، ولا يمكن التراجع عن هذه العملية من التطبيق.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد وإعادة التعيين'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _saving) return;
    setState(() { _saving = true; _error = null; _result = null; });
    try {
      if (!await ref.read(pointsAnalyticsConnectivityProvider).isOnline) {
        throw const PointsSeasonResetOfflineException();
      }
      final result = await ref.read(seasonResetRepositoryProvider).resetSeason(
        serviceId: widget.serviceId,
        password: _passwordController.text,
        confirmation: _nameController.text.trim(),
      );
      ref.invalidate(pointsAnalyticsCurrentBalanceProvider(widget.serviceId));
      ref.invalidate(pointsAnalyticsSeasonsProvider(widget.serviceId));
      final refreshed = await Future.wait<Object>([
        ref.read(pointsAnalyticsSeasonsProvider(widget.serviceId).future),
        ref.read(pointsAnalyticsCurrentBalanceProvider(widget.serviceId).future),
      ]);
      final seasons = refreshed[0] as List<PointsAnalyticsSeason>;
      final refreshedBalance = refreshed[1] as PointsAnalyticsResult;
      final matchingSeasons = seasons.where((s) => s.id == result.newSeasonId).toList();
      final newSeason = matchingSeasons.isEmpty ? null : matchingSeasons.first;
      if (!mounted) return;
      setState(() {
        _result = result;
        _newSeasonStartedAt = newSeason?.startedAt;
        _seasons = seasons;
        _balance = refreshedBalance;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم بدء موسم نقاط جديد بنجاح.')),
      );
    } catch (error) {
      if (!mounted) return;
      Object displayError = error;
      try {
        if (!await ref.read(pointsAnalyticsConnectivityProvider).isOnline) {
          displayError = const PointsSeasonResetOfflineException();
        }
      } catch (_) {
        displayError = const PointsSeasonResetOfflineException();
      }
      if (mounted) {
        setState(() => _error = pointsSeasonResetErrorMessage(displayError));
      }
    } finally {
      if (mounted) {
        _nameController.clear();
        _passwordController.clear();
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(pointsSeasonResetAccessProvider(widget.serviceId));
    return access.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => _denied(),
      data: (allowed) {
        if (!allowed) return _denied();
        if (!_loadStarted) {
          _loadStarted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _load();
          });
        }
        return _page(context);
      },
    );
  }

  Widget _denied() => const Scaffold(
    body: EmptyState(
      icon: Icons.lock_outline_rounded,
      title: 'غير مسموح',
      message: 'إعادة تعيين النقاط متاحة لمسؤول النظام وأمناء الخدمة فقط.',
    ),
  );

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = _balance?.summary;
    final currentSeasons = _seasons.where((s) => s.isCurrent).toList();
    final currentSeason = currentSeasons.isEmpty ? null : currentSeasons.first;
    final date = DateFormat('dd/MM/yyyy HH:mm');

    return Scaffold(
      appBar: AppBar(title: const Text('إعادة تعيين نقاط الموسم')),
      body: AppContent(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.error.withValues(alpha: 0.45)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.warning_amber_rounded, color: colors.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(child: Text('إجراء خطير لا يمكن التراجع عنه',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onErrorContainer, fontWeight: FontWeight.w700))),
                ]),
                const SizedBox(height: 10),
                Text(
                  '• ستصبح أرصدة جميع الطلاب في هذه الخدمة صفرًا عند بدء الموسم الجديد.\n'
                  '• سجل النقاط والحركات السابقة سيظل محفوظًا بالكامل.\n'
                  '• النقاط التي تم صرفها بالفعل لن تُضاف مرة أخرى.\n'
                  '• لن يمكن إلغاء عمليات الصرف التي تمت في الموسم القديم.\n'
                  '• لا يمكن التراجع عن إعادة التعيين من داخل التطبيق.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onErrorContainer, height: 1.55),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الوضع الحالي', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (summary != null)
                Row(children: [
                  Expanded(child: _Metric(
                    label: 'طلاب لديهم رصيد',
                    value: NumberFormat.decimalPattern('ar').format(
                      summary.positiveBalanceMembersCount))),
                  const SizedBox(width: 12),
                  Expanded(child: _Metric(
                    label: 'إجمالي النقاط المتبقية',
                    value: NumberFormat.decimalPattern('ar').format(summary.total))),
                ])
              else
                Text(_error ?? 'تعذر تحميل الأرصدة الحالية.'),
              if (currentSeason != null) ...[
                const SizedBox(height: 8),
                Text(
                  'الموسم الحالي بدأ في ' +
                  DateFormat('dd/MM/yyyy').format(currentSeason.startedAt),
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ],
              const SizedBox(height: 12),
              Text('يُنصح بتصدير بطاقات النقاط وحفظ نسخة من التحليلات قبل المتابعة.',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              Wrap(spacing: 8, children: [
                TextButton.icon(
                  onPressed: () => context.go('/service/' + widget.serviceId + '/points-store/cards'),
                  icon: const Icon(Icons.badge_outlined), label: const Text('تصدير البطاقات')),
                TextButton.icon(
                  onPressed: () => context.go('/service/' + widget.serviceId + '/points-store/analytics'),
                  icon: const Icon(Icons.query_stats_rounded), label: const Text('التحليلات')),
              ]),
            ])),
            const SizedBox(height: 16),
            AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('سجل المواسم السابقة', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_seasons.isEmpty && !_loading)
                const Text('لا توجد مواسم مسجلة.')
              else
                ..._seasons.map((season) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    season.isCurrent ? Icons.radio_button_checked : Icons.history_rounded,
                    color: season.isCurrent ? colors.primary : colors.onSurfaceVariant),
                  title: Text(season.isCurrent ? 'الموسم الحالي' : 'موسم سابق'),
                  subtitle: Text('بدأ ' + date.format(season.startedAt) +
                    (season.endedAt == null ? '' : ' • انتهى ' + date.format(season.endedAt!))),
                  trailing: Chip(label: Text(season.isCurrent ? 'مفتوح' : 'مغلق')),
                )),
            ])),
            const SizedBox(height: 16),
            AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('تأكيد الهوية والعملية', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('اكتب اسم الخدمة كما هو تمامًا، ثم أدخل كلمة مرور حسابك الحالي.',
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                enabled: !_saving,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'اسم الخدمة', hintText: 'اكتب اسم الخدمة بالكامل',
                  prefixIcon: Icon(Icons.drive_file_rename_outline)),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                enabled: !_saving,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                autofillHints: const [],
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور الحالية',
                  prefixIcon: Icon(Icons.lock_outline_rounded)),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) { if (_canSubmit) _submit(); },
              ),
              if (!_online || !_connectionChecked) ...[
                const SizedBox(height: 12),
                Text('هذه الشاشة تحتاج اتصالاً بالإنترنت',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.error, fontWeight: FontWeight.w600)),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, key: const Key('points_season_reset_error'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.error, fontWeight: FontWeight.w600)),
              ],
              if (_result != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('تم بدء موسم جديد بنجاح',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
                    Text(_newSeasonStartedAt == null
                      ? 'بدأ الموسم الجديد الآن.'
                      : 'بدأ في ' + date.format(_newSeasonStartedAt!),
                      style: theme.textTheme.bodyMedium?.copyWith(color: colors.onPrimaryContainer)),
                    Text('تم تصفير أرصدة ' + _result!.studentsWithBalance.toString() +
                      ' طالبًا، بإجمالي ' +
                      NumberFormat.decimalPattern('ar').format(_result!.pointsCleared) + ' نقطة.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: colors.onPrimaryContainer)),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('points_season_reset_submit'),
                onPressed: _canSubmit ? _submit : null,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                  disabledBackgroundColor: colors.surfaceContainerHighest,
                  disabledForegroundColor: colors.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(vertical: 16)),
                icon: _saving
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.restart_alt_rounded),
                label: Text(_saving ? 'جارٍ إعادة تعيين الموسم...' : 'إعادة تعيين نقاط الموسم'),
              ),
            ])),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
      Text(label, style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }
}
