import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/ui/app_ui.dart';
import '../../../core/network/connectivity_service.dart';
import '../domain/entities/points_store_operator.dart';
import '../domain/repositories/points_store_operator_repository.dart';
import 'points_store_operator_error_messages.dart';
import 'points_store_operators_providers.dart';

class PointsStoreOperatorsPage extends ConsumerStatefulWidget {
  const PointsStoreOperatorsPage({
    super.key,
    required this.serviceId,
  });

  final String serviceId;

  @override
  ConsumerState<PointsStoreOperatorsPage> createState() =>
      _PointsStoreOperatorsPageState();
}

class _PointsStoreOperatorsPageState
    extends ConsumerState<PointsStoreOperatorsPage> {
  final _searchController = TextEditingController();
  final _busyUserIds = <String>{};
  late final ConnectivityService _connectivity;
  StreamSubscription<bool>? _connectivitySubscription;
  String _search = '';
  bool _connectivityLoaded = false;
  bool _isOnline = false;

  @override
  void initState() {
    super.initState();
    _connectivity = ref.read(pointsStoreConnectivityServiceProvider);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      (online) {
        if (mounted) {
          setState(() {
            _isOnline = online;
            _connectivityLoaded = true;
          });
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() {
            _isOnline = false;
            _connectivityLoaded = true;
          });
        }
      },
    );
    Future.microtask(_readConnectivity);
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _readConnectivity() async {
    try {
      final online = await _connectivity.isOnline;
      if (!mounted) return;
      setState(() {
        _isOnline = online;
        _connectivityLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isOnline = false;
        _connectivityLoaded = true;
      });
    }
  }

  Future<void> _changePermission(PointsStoreOperator servant) async {
    if (!_connectivityLoaded || !_isOnline || _busyUserIds.contains(servant.userId)) {
      return;
    }

    final granting = !servant.hasPermission;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد الإجراء'),
        content: Text(
          granting
              ? 'منح هذا الخادم صلاحية خصم نقاط الطلاب؟'
              : 'إلغاء صلاحية خصم نقاط الطلاب عن هذا الخادم؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(granting ? 'منح الصلاحية' : 'إلغاء الصلاحية'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!_connectivityLoaded || !_isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('هذه الشاشة تحتاج اتصالاً بالإنترنت'),
        ),
      );
      return;
    }

    setState(() => _busyUserIds.add(servant.userId));
    final repository = ref.read(pointsStoreOperatorRepositoryProvider);
    try {
      if (granting) {
        await repository.grant(widget.serviceId, servant.userId);
      } else {
        await repository.revoke(widget.serviceId, servant.userId);
      }
    } catch (error) {
      try {
        await _refreshFromServer();
      } catch (_) {
        // Preserve the original RPC error if the recovery refresh also fails.
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(pointsStoreOperatorErrorMessage(error))),
        );
      }
      _finishOperation(servant.userId);
      return;
    }

    try {
      await _refreshFromServer();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              granting
                  ? 'تم منح صلاحية نقطة البيع بنجاح.'
                  : 'تم إلغاء صلاحية نقطة البيع بنجاح.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تنفيذ الإجراء، لكن تعذر تحديث القائمة. اسحب للتحديث أو أعد المحاولة.'),
          ),
        );
      }
    } finally {
      _finishOperation(servant.userId);
    }
  }

  Future<void> _refreshFromServer() async {
    ref.invalidate(pointsStoreOperatorsProvider(widget.serviceId));
    await ref.read(pointsStoreOperatorsProvider(widget.serviceId).future);
  }

  void _finishOperation(String userId) {
    if (!mounted) return;
    setState(() => _busyUserIds.remove(userId));
  }

  String _roleLabel(String role) => switch (role) {
        'overall_leader' => 'أمين الخدمة',
        'overall_helper' => 'مساعد أمين الخدمة',
        'stage_leader' => 'أمين المرحلة',
        'class_leader' => 'أمين الفصل',
        'class_servant' => 'خادم الفصل',
        _ => 'خادم',
      };

  List<PointsStoreOperator> _filtered(List<PointsStoreOperator> operators) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return operators;
    return operators
        .where((operator) =>
            operator.servantName.toLowerCase().contains(query) ||
            _roleLabel(operator.role).toLowerCase().contains(query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(
      pointsStoreOperatorsAccessProvider(widget.serviceId),
    );
    if (access.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (access.hasError || access.value != true) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'لا تملك صلاحية إدارة إذن نقطة البيع',
          message: 'يقتصر هذا القسم على مسؤول النظام وأمناء الخدمة النشطين.',
        ),
      );
    }

    final operatorsValue = ref.watch(
      pointsStoreOperatorsProvider(widget.serviceId),
    );
    final canChange = _connectivityLoaded && _isOnline;

    return Scaffold(
      appBar: AppBar(title: const Text('صلاحية نقطة البيع')),
      body: AppContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تتيح هذه الصلاحية للخادم مسح بطاقات التلاميذ وخصم النقاط من رصيدهم عند الشراء.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            if (!canChange)
              Container(
                key: const Key('points_store_offline_message'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'هذه الشاشة تحتاج اتصالاً بالإنترنت',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    if (!_connectivityLoaded)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: operatorsValue.when(
                loading: () => const LoadingView(message: 'جاري تحميل الخدام...'),
                error: (error, stack) => EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'تعذر تحميل قائمة الخدام',
                  message: 'تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.',
                  action: FilledButton.icon(
                    onPressed: () => ref.invalidate(
                      pointsStoreOperatorsProvider(widget.serviceId),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('إعادة المحاولة'),
                  ),
                ),
                data: (operators) {
                  final filtered = _filtered(operators);
                  return Column(
                    children: [
                      if (operators.length > 6) ...[
                        TextField(
                          controller: _searchController,
                          onChanged: (value) => setState(() => _search = value),
                          decoration: const InputDecoration(
                            hintText: 'ابحث باسم الخادم أو دوره',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Expanded(
                        child: filtered.isEmpty
                            ? EmptyState(
                                icon: Icons.people_outline_rounded,
                                title: operators.isEmpty
                                    ? 'لا يوجد خدام نشطون في هذه الخدمة'
                                    : 'لا توجد نتائج مطابقة للبحث',
                              )
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final servant = filtered[index];
                                  final automatic =
                                      servant.role == 'overall_leader' ||
                                          servant.role == 'overall_helper';
                                  final busy =
                                      _busyUserIds.contains(servant.userId);
                                  return AppCard(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: Theme.of(context)
                                              .colorScheme
                                              .primaryContainer,
                                          foregroundColor: Theme.of(context)
                                              .colorScheme
                                              .onPrimaryContainer,
                                          child: Text(
                                            servant.servantName.isEmpty
                                                ? '؟'
                                                : servant.servantName.characters.first,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                servant.servantName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _roleLabel(servant.role),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              if (automatic) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  'يملك الصلاحية تلقائياً',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .primary,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (!automatic)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (busy)
                                                const SizedBox(
                                                  key: Key('points_store_switch_progress'),
                                                  width: 18,
                                                  height: 18,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                ),
                                              Switch(
                                                key: Key(
                                                  'points_store_switch_${servant.userId}',
                                                ),
                                                value: servant.hasPermission,
                                                onChanged: canChange && !busy
                                                    ? (_) => _changePermission(
                                                          servant,
                                                        )
                                                    : null,
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
