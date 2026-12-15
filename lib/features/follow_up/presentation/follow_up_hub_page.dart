import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/ui/app_ui.dart';
import '../../../core/tour/tour.dart';
import '../domain/entities/case_status.dart';
import 'absence_prioritization_page.dart';
import 'follow_up_case_providers.dart';
import 'pages/create_follow_up_case_page.dart';
import 'pages/follow_up_case_details_page.dart';
import 'pages/student_follow_up_profile_page.dart';
import 'tours/follow_up_tours.dart';
import 'weekly_follow_up_page.dart';
import 'widgets/follow_up_activity_card.dart';
import 'widgets/follow_up_case_card.dart';
import 'widgets/follow_up_student_card.dart';
import 'widgets/quick_follow_up_sheet.dart';

enum _StudentFilter { all, mostAbsent, needsFollowUp, previouslyFollowedUp }

enum _StudentSort { mostAbsences, alphabetical, latestFollowUp }

class FollowUpHubPage extends ConsumerStatefulWidget {
  const FollowUpHubPage({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<FollowUpHubPage> createState() => _FollowUpHubPageState();
}

class _FollowUpHubPageState extends ConsumerState<FollowUpHubPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Student Tab State
  String _studentQuery = '';
  _StudentFilter _studentFilter = _StudentFilter.all;
  _StudentSort _studentSort = _StudentSort.mostAbsences;

  // Cases Tab State
  String _caseQuery = '';
  CaseStatus? _caseStatusFilter; // null = all

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المتابعة والرعاية'),
        actions: [
          IconButton(
            key: const Key('follow_up_weekly'),
            tooltip: 'متابعات الأسبوع',
            icon: const Icon(Icons.date_range_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => WeeklyFollowUpPage(serviceId: widget.serviceId),
              ),
            ),
          ),
          IconButton(
            key: const Key('follow_up_priority'),
            tooltip: 'أولوية الغياب المتتالي',
            icon: const Icon(Icons.assignment_late_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    AbsencePrioritizationPage(serviceId: widget.serviceId),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(72.0),
          child: TourTarget(
            id: FollowUpTourIds.hubTabs,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: const [
                Tab(icon: Icon(Icons.school_rounded, size: 18), text: 'الطلاب'),
                Tab(
                  icon: Icon(Icons.folder_shared_rounded, size: 18),
                  text: 'حالات المتابعة',
                ),
                Tab(
                  icon: Icon(Icons.history_rounded, size: 18),
                  text: 'سجل الأنشطة',
                ),
              ],
            ),
          ),
        ),
      ),
      body: AppContent(
        maxWidth: 960,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildStudentsTab(theme),
            _buildCasesTab(theme),
            _buildActivityLogTab(theme),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('فتح حالة متابعة'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CreateFollowUpCasePage(serviceId: widget.serviceId),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // SECTION A: STUDENTS TAB
  // ===========================================================================

  Widget _buildStudentsTab(ThemeData theme) {
    final studentsAsync = ref.watch(
      followUpStudentItemsProvider(widget.serviceId),
    );

    return studentsAsync.when(
      data: (items) {
        // 1. Filter
        final filtered = items.where((item) {
          if (_studentQuery.isNotEmpty) {
            final q = _studentQuery.toLowerCase();
            final matchesName = item.student.name.toLowerCase().contains(q);
            final matchesClass = item.className.toLowerCase().contains(q);
            if (!matchesName && !matchesClass) return false;
          }

          return switch (_studentFilter) {
            _StudentFilter.all => true,
            _StudentFilter.mostAbsent => item.absenceCount >= 2,
            _StudentFilter.needsFollowUp => item.needsFollowUp,
            _StudentFilter.previouslyFollowedUp => item.wasPreviouslyFollowedUp,
          };
        }).toList();

        // 2. Sort
        switch (_studentSort) {
          case _StudentSort.mostAbsences:
            filtered.sort((a, b) => b.absenceCount.compareTo(a.absenceCount));
          case _StudentSort.alphabetical:
            filtered.sort((a, b) => a.student.name.compareTo(b.student.name));
          case _StudentSort.latestFollowUp:
            filtered.sort((a, b) {
              final dateA = a.latestFollowUpDate ?? '';
              final dateB = b.latestFollowUpDate ?? '';
              return dateB.compareTo(dateA);
            });
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          children: [
            // Search Input
            TourTarget(
              id: FollowUpTourIds.hubFilter,
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  hintText: 'ابحث باسم التلميذ أو الفصل...',
                  suffixIcon: _studentQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => setState(() => _studentQuery = ''),
                        ),
                ),
                onChanged: (val) => setState(() => _studentQuery = val.trim()),
              ),
            ),
            const SizedBox(height: 12),

            // Filter Chips & Sort Controls
            ScrollableChipRow(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
              child: Row(
                children: [
                  _buildStudentFilterChip(
                    'الكل (${items.length})',
                    _StudentFilter.all,
                  ),
                  const SizedBox(width: 8),
                  _buildStudentFilterChip(
                    'الأكثر غياباً (≥2)',
                    _StudentFilter.mostAbsent,
                  ),
                  const SizedBox(width: 8),
                  _buildStudentFilterChip(
                    'يحتاج متابعة',
                    _StudentFilter.needsFollowUp,
                  ),
                  const SizedBox(width: 8),
                  _buildStudentFilterChip(
                    'تمت متابعتهم',
                    _StudentFilter.previouslyFollowedUp,
                  ),
                  const SizedBox(width: 14),
                  Container(
                    height: 24,
                    width: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                  const SizedBox(width: 14),
                  // Sort Dropdown
                  PopupMenuButton<_StudentSort>(
                    tooltip: 'ترتيب حسب',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sort_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            switch (_studentSort) {
                              _StudentSort.mostAbsences => 'الأكثر غياباً',
                              _StudentSort.alphabetical => 'أبجدياً',
                              _StudentSort.latestFollowUp => 'أحدث متابعة',
                            },
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    onSelected: (sort) => setState(() => _studentSort = sort),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _StudentSort.mostAbsences,
                        child: Text('الأكثر غياباً'),
                      ),
                      PopupMenuItem(
                        value: _StudentSort.alphabetical,
                        child: Text('أبجدياً (أ - ي)'),
                      ),
                      PopupMenuItem(
                        value: _StudentSort.latestFollowUp,
                        child: Text('أحدث متابعة'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (filtered.isEmpty)
              const TourTarget(
                id: FollowUpTourIds.hubFirstCard,
                child: EmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'لا يوجد طلاب يطابقون البحث أو الفلتر',
                  message: 'جرّب تغيير عبارة البحث أو اختيار فلتر آخر.',
                ),
              )
            else
              ...filtered.asMap().entries.map((entry) {
                final item = entry.value;
                final card = FollowUpStudentCard(
                  item: item,
                  headerTourTargetId: entry.key == 0
                      ? FollowUpTourIds.hubFirstCard
                      : null,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudentFollowUpProfilePage(
                        serviceId: widget.serviceId,
                        studentItem: item,
                      ),
                    ),
                  ),
                  onLogFollowUp: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => QuickFollowUpSheet(
                      serviceId: widget.serviceId,
                      item: item,
                    ),
                  ),
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: card,
                );
              }),
          ],
        );
      },
      loading: () => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        itemCount: 5,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final scheme = Theme.of(context).colorScheme;
          return AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(backgroundColor: scheme.surfaceContainerHighest),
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
                const SizedBox(width: 8),
                Container(
                  width: 42,
                  height: 14,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          );
        },
      ),
      error: (err, _) {
        debugPrint('Failed to load students for follow-up: $err');
        return EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'تعذر تحميل الطلاب',
          message: 'تحقق من الاتصال ثم حاول تحديث القائمة.',
          action: FilledButton.icon(
            onPressed: () =>
                ref.invalidate(followUpStudentItemsProvider(widget.serviceId)),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة المحاولة'),
          ),
        );
      },
    );
  }

  Widget _buildStudentFilterChip(String label, _StudentFilter filter) {
    final theme = Theme.of(context);
    final isSelected = _studentFilter == filter;
    return ChoiceChip(
      selected: isSelected,
      label: Text(label),
      selectedColor: theme.colorScheme.primary,
      checkmarkColor: theme.colorScheme.onPrimary,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface,
      ),
      onSelected: (selected) {
        if (selected) setState(() => _studentFilter = filter);
      },
    );
  }

  // ===========================================================================
  // SECTION B: FOLLOW-UP CASES TAB
  // ===========================================================================

  Widget _buildCasesTab(ThemeData theme) {
    final casesAsync = ref.watch(
      followUpCasesInScopeProvider(widget.serviceId),
    );

    return casesAsync.when(
      data: (cases) {
        final filtered = cases.where((c) {
          if (_caseStatusFilter != null && c.status != _caseStatusFilter) {
            return false;
          }
          if (_caseQuery.isNotEmpty) {
            final q = _caseQuery.toLowerCase();
            final matchesTitle = c.title.toLowerCase().contains(q);
            final matchesStudent =
                c.studentName?.toLowerCase().contains(q) ?? false;
            final matchesClass =
                c.className?.toLowerCase().contains(q) ?? false;
            if (!matchesTitle && !matchesStudent && !matchesClass) return false;
          }
          return true;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          children: [
            // Search Input
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                hintText: 'ابحث في الحالات أو اسم التلميذ...',
                suffixIcon: _caseQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () => setState(() => _caseQuery = ''),
                      ),
              ),
              onChanged: (val) => setState(() => _caseQuery = val.trim()),
            ),
            const SizedBox(height: 12),

            // Status Filter Chips
            ScrollableChipRow(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
              child: Row(
                children: [
                  ChoiceChip(
                    selected: _caseStatusFilter == null,
                    label: Text('الكل (${cases.length})'),
                    selectedColor: theme.colorScheme.primary,
                    checkmarkColor: theme.colorScheme.onPrimary,
                    labelStyle: TextStyle(
                      color: _caseStatusFilter == null
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                      fontWeight: _caseStatusFilter == null
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 13,
                    ),
                    onSelected: (selected) {
                      if (selected) setState(() => _caseStatusFilter = null);
                    },
                  ),
                  const SizedBox(width: 8),
                  ...CaseStatus.values.map((status) {
                    final count = cases.where((c) => c.status == status).length;
                    final isSelected = _caseStatusFilter == status;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: ChoiceChip(
                        selected: isSelected,
                        label: Text('${status.arabicLabel} ($count)'),
                        selectedColor: theme.colorScheme.primary,
                        checkmarkColor: theme.colorScheme.onPrimary,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurface,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          fontSize: 13,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _caseStatusFilter = status);
                          }
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (filtered.isEmpty)
              const EmptyState(
                icon: Icons.folder_off_outlined,
                title: 'لا توجد حالات متابعة تطابق الفلتر',
                message: 'اضغط على الزر أدناه لفتح حالة متابعة جديدة.',
              )
            else
              ...filtered.map(
                (c) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FollowUpCaseCard(
                    caseItem: c,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FollowUpCaseDetailsPage(
                          serviceId: widget.serviceId,
                          caseId: c.id,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const LoadingView(message: 'جاري تحميل حالات المتابعة...'),
      error: (err, _) {
        return const EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'تعذر تحميل الحالات',
          message: 'حاول تحديث القائمة.',
        );
      },
    );
  }

  // ===========================================================================
  // SECTION C: ACTIVITY LOG TAB
  // ===========================================================================

  Widget _buildActivityLogTab(ThemeData theme) {
    final activitiesAsync = ref.watch(
      followUpActivitiesInScopeProvider(widget.serviceId),
    );

    return activitiesAsync.when(
      data: (activities) {
        if (activities.isEmpty) {
          return const EmptyState(
            icon: Icons.history_toggle_off_rounded,
            title: 'لا توجد أنشطة مسجلة بعد في نطاقك',
            message:
                'سجل الأنشطة يعرض تغذية زمنية لجميع الاتصالات والافتقادات مع هوية كل كاتب.',
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          itemCount: activities.length,
          itemBuilder: (context, index) {
            final act = activities[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FollowUpActivityCard(
                activity: act,
                showCaseInfo: true,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FollowUpCaseDetailsPage(
                      serviceId: widget.serviceId,
                      caseId: act.caseId,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const LoadingView(message: 'جاري تحميل سجل الأنشطة...'),
      error: (err, _) {
        return const EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'تعذر تحميل الأنشطة',
          message: 'حاول تحديث القائمة.',
        );
      },
    );
  }
}
