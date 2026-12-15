import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_colors.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../auth/domain/entities/servant_profile.dart';
import '../../service/domain/entities/service_class.dart';
import '../../service/domain/entities/stage.dart';
import '../../service/presentation/service_providers.dart';
import 'servant_providers.dart';
import 'servant_management_dialogs.dart';
import 'servant_role_filter.dart';
import '../../../app/ui/app_ui.dart';
import '../../../core/tour/tour.dart';
import '../../../core/ui/phone_contact_actions.dart';
import 'tours/servants_tours.dart';

class ServantManagementPage extends ConsumerStatefulWidget {
  const ServantManagementPage({
    super.key,
    required this.serviceId,
    this.openAddOnLoad = false,
  });

  final String serviceId;
  final bool openAddOnLoad;

  @override
  ConsumerState<ServantManagementPage> createState() =>
      _ServantManagementPageState();
}

class _ServantManagementPageState extends ConsumerState<ServantManagementPage> {
  String search = '';
  String statusFilter = 'all';
  String roleFilter = 'all';
  List<Stage> stages = [];
  List<ServiceClass> classes = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await _loadHierarchy();
      if (widget.openAddOnLoad && mounted) _addServant();
    });
  }

  Future<void> _loadHierarchy() async {
    final service = ref.read(serviceRepositoryProvider);
    try {
      await service.refreshStages(widget.serviceId);
      final localStages = await service.getStages(widget.serviceId);
      for (final stage in localStages) {
        await service.refreshClasses(stage.id);
      }
      final localClasses = <ServiceClass>[];
      for (final stage in localStages) {
        localClasses.addAll(await service.getClasses(stage.id));
      }
      if (!mounted) return;
      setState(() {
        stages = localStages;
        classes = localClasses;
      });
    } catch (_) {
      final localStages = await service.getStages(widget.serviceId);
      final localClasses = <ServiceClass>[];
      for (final stage in localStages) {
        localClasses.addAll(await service.getClasses(stage.id));
      }
      if (!mounted) return;
      setState(() {
        stages = localStages;
        classes = localClasses;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(servantRepositoryProvider);
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final currentProfile = ref
        .watch(currentServantProfileProvider)
        .asData
        ?.value;
    final isServiceOverallAdmin =
        currentProfile != null &&
        currentProfile.serviceId == widget.serviceId &&
        currentProfile.isActive &&
        (currentProfile.role == 'overall_leader' ||
            currentProfile.role == 'overall_helper');
    final canAssignServants = isSuperAdmin || isServiceOverallAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الخدام'),
        actions: [
          if (canAssignServants)
            TourTarget(
              id: ServantsTourIds.addButton,
              child: IconButton(
                key: const Key('servants_add'),
                tooltip: 'إضافة خادم',
                onPressed: _addServant,
                icon: const Icon(Icons.person_add_alt_1_rounded),
              ),
            ),
          TourTarget(
            id: ServantsTourIds.refreshButton,
            child: IconButton(
              tooltip: 'تحديث',
              onPressed: () async {
                await repository.refresh(widget.serviceId);
                await _loadHierarchy();
              },
              icon: const Icon(Icons.refresh),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<ServantProfile>>(
        stream: repository.watchForService(widget.serviceId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppContent(
              child: EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'تعذر تحميل قائمة الخدام',
                message: 'تحقق من الاتصال ثم حاول التحديث مرة أخرى.',
                action: FilledButton.icon(
                  onPressed: () async {
                    await repository.refresh(widget.serviceId);
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('إعادة المحاولة'),
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            final scheme = Theme.of(context).colorScheme;
            return AppContent(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 16),
                itemCount: 4,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 14,
                              width: 150,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              height: 10,
                              width: 210,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          final all = snapshot.data ?? const <ServantProfile>[];
          final filtered = all.where((servant) {
            final matchesSearch =
                search.trim().isEmpty ||
                servant.name.contains(search.trim()) ||
                (servant.phone ?? '').contains(search.trim());
            final matchesStatus =
                statusFilter == 'all' || servant.accountStatus == statusFilter;
            final matchesRole =
                roleFilter == 'all' || servant.role == roleFilter;
            return matchesSearch && matchesStatus && matchesRole;
          }).toList();

          final activeCount = all
              .where((s) => s.accountStatus == 'active')
              .length;
          final pendingCount = all
              .where((s) => s.accountStatus == 'pending')
              .length;

          return AppContent(
            maxWidth: 900,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isMobile = constraints.maxWidth < 768;
                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    isMobile ? 16 : 20,
                    isMobile ? 12 : 16,
                    isMobile ? 16 : 20,
                    32,
                  ),
                  children: [
                    if (isMobile)
                      _buildCompactMobileStatsRow(
                        context,
                        total: all.length,
                        active: activeCount,
                        pending: pendingCount,
                      )
                    else
                      ResponsiveMetricGrid(
                        spacing: 10,
                        children: [
                          ModernMetricCard(
                            label: 'إجمالي الخدام',
                            value: '${all.length}',
                            icon: Icons.people_outline_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          ModernMetricCard(
                            label: 'نشط',
                            value: '$activeCount',
                            icon: Icons.check_circle_outline_rounded,
                            color: AppColors.of(context).present.foreground,
                          ),
                          ModernMetricCard(
                            label: 'معلق',
                            value: '$pendingCount',
                            icon: Icons.hourglass_top_rounded,
                            color: AppColors.of(context).pending.foreground,
                          ),
                        ],
                      ),
                    SizedBox(height: isMobile ? 10 : 16),
                    if (isMobile)
                      TourTarget(
                        id: ServantsTourIds.filterBar,
                        child: _buildMobileFilterBar(context),
                      )
                    else
                      TourTarget(
                        id: ServantsTourIds.filterBar,
                        child: AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: 'بحث بالاسم أو الهاتف',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: search.isNotEmpty
                                      ? IconButton(
                                          tooltip: 'مسح البحث',
                                          icon: const Icon(Icons.clear_rounded),
                                          onPressed: () =>
                                              setState(() => search = ''),
                                        )
                                      : null,
                                ),
                                onChanged: (value) =>
                                    setState(() => search = value),
                              ),
                              const SizedBox(height: 12),
                              ServantRoleFilter(
                                selectedRole: roleFilter,
                                onChanged: (value) =>
                                    setState(() => roleFilter = value),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'حالة الحساب',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final option in const [
                                    ('all', 'الكل'),
                                    ('active', 'نشط'),
                                    ('pending', 'معلق'),
                                    ('inactive', 'غير نشط'),
                                  ])
                                    ChoiceChip(
                                      label: Text(option.$2),
                                      selected: statusFilter == option.$1,
                                      onSelected: (_) => setState(
                                        () => statusFilter = option.$1,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    SizedBox(height: isMobile ? 12 : 16),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.people_outline_rounded,
                        title: 'لا توجد خدام مطابقة',
                        message: 'جرّب تغيير البحث أو عوامل التصفية.',
                      )
                    else if (!isMobile)
                      AppCard(
                        padding: const EdgeInsets.all(8),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columnSpacing: 28,
                            headingRowHeight: 48,
                            dataRowMinHeight: 56,
                            dataRowMaxHeight: 64,
                            columns: [
                              const DataColumn(label: Text('الخادم')),
                              const DataColumn(label: Text('الدور')),
                              const DataColumn(label: Text('النطاق')),
                              const DataColumn(label: Text('الحالة')),
                              if (canAssignServants)
                                const DataColumn(label: Text('إجراءات')),
                            ],
                            rows: [
                              for (var i = 0; i < filtered.length; i++)
                                DataRow(
                                  onSelectChanged: canAssignServants
                                      ? (_) => _openEditor(filtered[i])
                                      : null,
                                  cells: [
                                    DataCell(
                                      i == 0
                                          ? TourTarget(
                                              id: ServantsTourIds.firstRow,
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      minHeight: 28,
                                                    ),
                                                child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerStart,
                                                  child: Text(filtered[i].name),
                                                ),
                                              ),
                                            )
                                          : Text(filtered[i].name),
                                    ),
                                    DataCell(
                                      Text(_roleLabel(filtered[i].role)),
                                    ),
                                    DataCell(
                                      Text(_assignmentLabel(filtered[i])),
                                    ),
                                    DataCell(
                                      _statusBadge(context, filtered[i]),
                                    ),
                                    if (canAssignServants)
                                      DataCell(
                                        _servantActionsMenu(
                                          filtered[i],
                                          isSuperAdmin,
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (var i = 0; i < filtered.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _buildMobileServantCard(
                                context,
                                filtered[i],
                                isSuperAdmin,
                                canAssignServants,
                                headerTourTargetId: i == 0
                                    ? ServantsTourIds.firstRow
                                    : null,
                              ),
                            ),
                        ],
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompactMobileStatsRow(
    BuildContext context, {
    required int total,
    required int active,
    required int pending,
  }) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Row(
      children: [
        Expanded(
          child: _compactStatCell(
            context,
            label: 'إجمالي الخدام',
            value: '$total',
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _compactStatCell(
            context,
            label: 'نشط',
            value: '$active',
            color: colors.present.foreground,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _compactStatCell(
            context,
            label: 'معلق',
            value: '$pending',
            color: colors.pending.foreground,
          ),
        ),
      ],
    );
  }

  Widget _compactStatCell(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileFilterBar(BuildContext context) {
    final activeFiltersCount =
        (roleFilter != 'all' ? 1 : 0) + (statusFilter != 'all' ? 1 : 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'بحث بالاسم أو الهاتف',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: search.isNotEmpty
                      ? IconButton(
                          tooltip: 'مسح البحث',
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () => setState(() => search = ''),
                        )
                      : null,
                ),
                onChanged: (value) => setState(() => search = value),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('servants_filter_button'),
              onPressed: () => _openMobileFilterSheet(context),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(
                activeFiltersCount > 0
                    ? 'تصفية ($activeFiltersCount)'
                    : 'تصفية',
              ),
            ),
          ],
        ),
        if (activeFiltersCount > 0) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (roleFilter != 'all')
                  InputChip(
                    label: Text('الدور: ${_roleLabel(roleFilter)}'),
                    onDeleted: () => setState(() => roleFilter = 'all'),
                  ),
                if (statusFilter != 'all')
                  InputChip(
                    label: Text('الحالة: ${_statusFilterLabel(statusFilter)}'),
                    onDeleted: () => setState(() => statusFilter = 'all'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _statusFilterLabel(String value) => switch (value) {
    'active' => 'نشط',
    'pending' => 'معلق',
    'inactive' => 'غير نشط',
    _ => 'الكل',
  };

  Future<void> _openMobileFilterSheet(BuildContext context) {
    final theme = Theme.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تصفية الخدام',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      if (roleFilter != 'all' || statusFilter != 'all')
                        TextButton(
                          onPressed: () {
                            setState(() {
                              roleFilter = 'all';
                              statusFilter = 'all';
                            });
                            setSheetState(() {});
                          },
                          child: const Text('إعادة ضبط'),
                        ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ServantRoleFilter(
                    selectedRole: roleFilter,
                    onChanged: (value) {
                      setState(() => roleFilter = value);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 14),
                  Text('حالة الحساب', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in const [
                        ('all', 'الكل'),
                        ('active', 'نشط'),
                        ('pending', 'معلق'),
                        ('inactive', 'غير نشط'),
                      ])
                        ChoiceChip(
                          label: Text(option.$2),
                          selected: statusFilter == option.$1,
                          onSelected: (_) {
                            setState(() => statusFilter = option.$1);
                            setSheetState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('تطبيق'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileServantCard(
    BuildContext context,
    ServantProfile servant,
    bool isSuperAdmin,
    bool canAssignServants, {
    String? headerTourTargetId,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final nameText = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 28),
      child: Text(servant.name, style: Theme.of(context).textTheme.titleMedium),
    );
    return AppCard(
      onTap: canAssignServants ? () => _openEditor(servant) : null,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: Text(
              servant.name.isEmpty ? '؟' : servant.name.characters.first,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (headerTourTargetId != null)
                  TourTarget(id: headerTourTargetId, child: nameText)
                else
                  nameText,
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _roleBadge(context, servant),
                    _statusBadge(context, servant),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _assignmentLabel(servant),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (servant.phone != null && servant.phone!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          servant.phone!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      PhoneContactActions(phone: servant.phone!, compact: true),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (canAssignServants) ...[
            const SizedBox(width: 4),
            _servantActionsMenu(servant, isSuperAdmin),
          ],
        ],
      ),
    );
  }

  Widget _roleBadge(BuildContext context, ServantProfile servant) {
    final scheme = Theme.of(context).colorScheme;
    return Chip(
      avatar: Icon(Icons.badge_outlined, size: 16, color: scheme.primary),
      label: Text(_roleLabel(servant.role)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _statusBadge(BuildContext context, ServantProfile servant) {
    final semantic = AppColors.of(context);
    final pair = switch (servant.accountStatus) {
      'active' => semantic.present,
      'pending' => semantic.pending,
      _ => semantic.absent,
    };
    final icon = switch (servant.accountStatus) {
      'active' => Icons.check_circle_outline_rounded,
      'pending' => Icons.hourglass_top_rounded,
      _ => Icons.block_outlined,
    };
    return Chip(
      avatar: Icon(icon, size: 16, color: pair.foreground),
      label: Text(
        _statusLabel(servant.accountStatus),
        style: TextStyle(color: pair.foreground),
      ),
      backgroundColor: pair.background,
      side: BorderSide(color: pair.foreground.withValues(alpha: 0.25)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _servantActionsMenu(ServantProfile servant, bool isSuperAdmin) {
    return PopupMenuButton<String>(
      tooltip: 'إجراءات الخادم',
      onSelected: (action) {
        if (action == 'edit') _openEditor(servant);
        if (action == 'delete') _deleteServant(servant);
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'edit',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.edit_outlined),
            title: Text('تعديل البيانات'),
          ),
        ),
        if (isSuperAdmin)
          const PopupMenuItem(
            value: 'delete',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.delete_outline_rounded),
              title: Text('حذف ملف الخادم'),
            ),
          ),
      ],
    );
  }

  String _assignmentLabel(ServantProfile servant) {
    if (servant.classId != null) {
      for (final item in classes) {
        if (item.id == servant.classId) return item.name;
      }
    }
    if (servant.stageId != null) {
      for (final item in stages) {
        if (item.id == servant.stageId) return item.name;
      }
    }
    return 'نطاق الخدمة بالكامل';
  }

  Future<void> _openEditor(ServantProfile servant) async {
    final result = await showDialog<ServantEditResult>(
      context: context,
      builder: (_) =>
          ServantEditDialog(servant: servant, stages: stages, classes: classes),
    );

    if (result == null) return;

    try {
      await ref
          .read(servantRepositoryProvider)
          .updateProfile(
            servantId: servant.id,
            name: result.name,
            phone: result.phone,
            birthDate: result.birthDate,
            workStudy: result.workStudy,
            role: result.role,
            stageId: result.stageId,
            classId: result.classId,
            accountStatus: result.accountStatus,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ التعديل محليًا وسيتم مزامنته.')),
      );
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ التعديل. حاول مرة أخرى.')),
      );
    }
  }

  Future<void> _addServant() async {
    final repository = ref.read(servantRepositoryProvider);
    final values = await showDialog<NewServantValues>(
      context: context,
      builder: (_) => NewServantDialog(
        stages: stages,
        classes: classes,
        onSearch: repository.findServantCandidates,
      ),
    );
    if (values == null || !mounted) return;
    try {
      await repository.assignServantToService(
        authUserId: values.authUserId,
        serviceId: widget.serviceId,
        role: values.role,
        stageId: values.stageId,
        classId: values.classId,
      );
      await repository.refresh(widget.serviceId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إضافة الخادم الحالي إلى الخدمة.')),
      );
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذرت إضافة الخادم. تحقق من البيانات وحاول مرة أخرى.'),
        ),
      );
    }
  }

  Future<void> _deleteServant(ServantProfile servant) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف ملف الخادم؟'),
        content: Text(
          'سيُحذف ${servant.name} من هذه الخدمة. لن يتم حذف حساب تسجيل الدخول نفسه.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف الملف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(servantRepositoryProvider).deleteProfile(servant.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف ملف الخادم محليًا وستتم مزامنته.'),
        ),
      );
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حذف ملف الخادم. حاول مرة أخرى.')),
        );
      }
    }
  }

  String _roleLabel(String role) => formatRoleLabel(role);
  /*
        'overall_leader' => 'أمين الخدمة',
        'overall_helper' => 'أمين مساعد',
        'stage_leader' => 'أمين المرحلة',
        'class_leader' => 'أمين الفصل',
        'class_servant' => 'خادم الفصل',
        _ => role,
      };*/

  String _statusLabel(String status) => switch (status) {
    'pending' => 'معلق',
    'active' => 'نشط',
    'inactive' => 'غير نشط',
    _ => status,
  };
}
