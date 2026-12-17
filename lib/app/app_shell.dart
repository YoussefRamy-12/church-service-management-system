import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/features/service_feature.dart';
import '../core/features/service_features_provider.dart';
import '../core/features/service_feature_tour_filter.dart';
import '../core/sync/sync_engine_provider.dart';
import '../core/sync/sync_queue_repository.dart';
import '../features/auth/domain/entities/session_identity.dart';

import '../core/auth/servant_role_normalization.dart';
import '../core/tour/tour.dart';
import 'tours/shell_tour.dart';
import '../features/attendance/presentation/tours/attendance_tours.dart';
import '../features/export/presentation/tours/export_tours.dart';
import '../features/follow_up/presentation/tours/follow_up_tours.dart';
import '../features/help/tours/help_tour.dart';
import '../features/reports/presentation/tours/reports_tours.dart';
import '../features/servants/presentation/tours/servants_tours.dart';
import '../features/service/presentation/tours/dashboard_tours.dart';
import '../features/service/presentation/tours/service_settings_tours.dart';
import '../features/settings/presentation/tours/account_settings_tour.dart';
import '../features/spiritual_notebook/presentation/tours/notebook_tours.dart';
import '../features/students/presentation/tours/students_tours.dart';
import '../features/weekly_prep/presentation/tours/weekly_prep_tours.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/follow_up/presentation/follow_up_case_providers.dart';
import '../features/service/presentation/service_providers.dart';
import '../features/points_store/points_store.dart';
import '../features/bonus_points/bonus_points.dart';
import '../features/bonus_points/presentation/tours/bonus_points_tours.dart';
import 'design/app_radii.dart';
import 'design/app_spacing.dart';
import 'ui/app_ui.dart';
import 'ui/components/sync_badge.dart';
import 'ui/responsive.dart';


bool _isFullScreenFlow(String path, String serviceId) {
  final servicePrefix = '/service/$serviceId';
  final servicePath = path.startsWith(servicePrefix)
      ? path.substring(servicePrefix.length)
      : path;
  return servicePath.startsWith('/attendance/session/') ||
      servicePath.startsWith('/spiritual-notebook/student/') ||
      servicePath.startsWith('/points-store/pos') ||
      RegExp(r'^/attendance/[^/]+/[^/]+$').hasMatch(path);
}

({ScreenTour? tour, TourLaunchMode mode, bool ready, int requiredMountedTargets}) resolveServiceTour(
  String location, {
  required String serviceId,
  required String role,
  required bool canAddStudents,
}) {
  final prefix = '/service/$serviceId';
  final path = location.startsWith(prefix)
      ? location.substring(prefix.length)
      : location;
  if (path == '/dashboard') {
    return (tour: dashboardTourForRole(role), mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 2);
  }
  if (path.startsWith('/stage/')) {
    return (
      tour: path.contains('/class/') ? classDashboardTour : stageDashboardTour,
      mode: TourLaunchMode.prompt,
      ready: true,
      requiredMountedTargets: 1,
    );
  }
  if (path == '/students') {
    return (tour: StudentsTours.studentsTour(canAdd: canAddStudents), mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 3);
  }
  if (path == '/attendance') {
    return (tour: meetingListTourForRole(role), mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 2);
  }
  if (path.startsWith('/attendance/class-picker/')) {
    return (tour: attendanceClassPickerTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path.startsWith('/attendance/session/')) {
    return (tour: attendanceSessionTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/settings/meetings') {
    return (tour: meetingSchedulesTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/follow-up') {
    return (tour: followUpHubTour, mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 3);
  }
  if (path == '/reports') {
    return (tour: reportsTour, mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 3);
  }
  if (path == '/prep') {
    return (tour: weeklyPrepTourForRole(role), mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 2);
  }
  if (path == '/bonus-points') {
    return (tour: bonusPointsTourForRole(role), mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/spiritual-notebook') {
    return (tour: spiritualNotebookTourForRole(role), mode: TourLaunchMode.automatic, ready: true, requiredMountedTargets: 2);
  }
  if (path.startsWith('/spiritual-notebook/student/')) {
    return (tour: spiritualNotebookStudentTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path.startsWith('/help')) {
    return (tour: helpTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/servants') {
    return (tour: servantsTourForRole(role), mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/export') {
    return (tour: exportTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/graduation') {
    return (tour: graduationTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/my-settings') {
    return (tour: accountSettingsTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/settings') {
    return (tour: serviceSettingsTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/settings/branding') {
    return (tour: serviceBrandingTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/settings/structure') {
    return (tour: structureSettingsTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  if (path == '/settings/system') {
    return (tour: systemSettingsTour, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
  }
  return (tour: null, mode: TourLaunchMode.prompt, ready: true, requiredMountedTargets: 1);
}

Widget _buildScreenTourHost({
  required String location,
  required String serviceId,
  required String role,
  required bool roleReady,
  required bool canAddStudents,
  required ServiceFeatureRegistry featureRegistry,
  required ServiceFeatureSnapshot featureFlags,
  required Widget child,
}) {
  final config = resolveServiceTour(
    location,
    serviceId: serviceId,
    role: role,
    canAddStudents: canAddStudents,
  );
  final tour = filterServiceFeatureTour(config.tour, featureFlags, featureRegistry);
  if (tour == null || tour.screenId == 'dashboard' || tour.screenId == 'students') {
    return child;
  }
  return TourScreenHost(
    tour: tour,
    role: role,
    mode: config.mode,
    ready: config.ready && roleReady,
    requiredMountedTargets: config.requiredMountedTargets,
    showHelpMenu: _isFullScreenFlow(location, serviceId),
    child: child,
  );
}

/// Responsive application navigation for service-scoped routes.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.serviceId, required this.child});

  final String serviceId;
  final Widget child;

  static const _items = <_NavItem>[
    _NavItem('الرئيسية', Icons.dashboard_rounded, 'dashboard'),
    _NavItem('التلاميذ', Icons.school_rounded, 'students'),
    _NavItem(
      'النوتة الروحية',
      Icons.auto_stories_rounded,
      'spiritual-notebook',
    ),
    _NavItem('الحضور', Icons.how_to_reg_rounded, 'attendance'),
    _NavItem('المتابعة', Icons.phone_in_talk_rounded, 'follow-up'),
    _NavItem('التقارير', Icons.insights_rounded, 'reports'),
    _NavItem('تحضيري', Icons.menu_book_rounded, 'prep'),
    _NavItem('الخدام', Icons.supervised_user_circle_rounded, 'servants'),
    _NavItem('تصدير البيانات', Icons.file_download_rounded, 'export'),
    _NavItem('التخرج', Icons.school_outlined, 'graduation'),
    _NavItem('إعدادات الخدمة', Icons.settings_rounded, 'settings'),
    _NavItem('بيانات الخدمة', Icons.badge_outlined, 'settings/branding'),
    _NavItem('متجر النقاط', Icons.point_of_sale_rounded, 'settings/points-store/operators'),
    _NavItem('تحليلات النقاط', Icons.query_stats_rounded, 'points-store/analytics'),
    _NavItem('إعادة تعيين نقاط الموسم', Icons.warning_amber_rounded, 'points-store/season-reset'),
    _NavItem('بطاقات النقاط', Icons.badge_rounded, 'points-store/cards'),
    _NavItem('نقطة البيع', Icons.qr_code_scanner_rounded, 'points-store/pos'),
    _NavItem('مكافآت إضافية', Icons.stars_rounded, 'bonus-points'),
    _NavItem('حسابي', Icons.account_circle_rounded, 'my-settings'),
    _NavItem('المساعدة', Icons.help_outline_rounded, 'help'),
  ];

  static const _primarySegments = <String>[
    'dashboard',
    'attendance',
    'students',
    'follow-up',
  ];

  static const _primaryLabels = <String, String>{
    'dashboard': 'الرئيسية',
    'attendance': 'الحضور',
    'students': 'التلاميذ',
    'follow-up': 'المتابعة',
  };

  bool _canSeeManagement(String? role) =>
      role == 'overall_leader' || role == 'overall_helper';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featureRegistry = ref.watch(serviceFeatureRegistryProvider);
    final featureState = ref.watch(serviceFeaturesProvider(serviceId));
    final featureFlags = featureState.hasValue
        ? featureState.value!
        : ServiceFeatureSnapshot.offlineDefaults(featureRegistry);
    ref.listen(serviceFeaturesProvider(serviceId), (previous, next) {
      if (next.hasValue) {
        GoRouter.of(context).refresh();
      }
    });
    final location = GoRouterState.of(context).uri.path;
    final profileValue = ref.watch(currentServantProfileProvider);
    final profile = profileValue.hasValue ? profileValue.value : null;
    final identityValue = ref.watch(currentSessionIdentityProvider);
    final identity = identityValue.hasValue ? identityValue.value : null;
    final isSuperAdmin = identity is SuperAdminIdentity;
    final canSwitchService =
        isSuperAdmin || identity is MultiServiceServantIdentity;
    final role = profile == null ? null : normalizeServantRole(profile.role);
    final canManage = isSuperAdmin || _canSeeManagement(role);
    final brandingAccess = ref.watch(serviceBrandingAccessProvider(serviceId));
    final canEditBranding =
        brandingAccess.hasValue && brandingAccess.value == true;
    final pointsStoreAccess =
        ref.watch(pointsStoreOperatorsAccessProvider(serviceId));
    final canManagePointsStore =
        pointsStoreAccess.hasValue && pointsStoreAccess.value == true;
    final pointsPosAccess = ref.watch(pointsStorePosAccessProvider(serviceId));
    final canUsePointsStorePos =
        pointsPosAccess.hasValue && pointsPosAccess.value == true;
    final pointsAnalyticsAccess =
        ref.watch(pointsStoreAnalyticsAccessProvider(serviceId));
    final canViewPointsAnalytics =
        pointsAnalyticsAccess.hasValue && pointsAnalyticsAccess.value == true;
    final manualBonusAccess = featureFlags.isEnabled('bonus_points', featureRegistry)
        ? ref.watch(manualBonusAccessProvider(serviceId))
        : null;
    final canUseManualBonus = manualBonusAccess?.hasValue == true &&
        manualBonusAccess?.value?.canOpen == true;
    final pointsSeasonResetAccess = ref.watch(
      pointsSeasonResetAccessProvider(serviceId),
    );
    final canResetPointsStore =
        pointsSeasonResetAccess.hasValue && pointsSeasonResetAccess.value == true;
    final displayName = profile?.name ?? (isSuperAdmin ? 'مسؤول النظام' : null);
    final pageTitle = _pageTitle(location);
    final visibleItems = _visibleItems(
      role,
      isSuperAdmin: isSuperAdmin,
      canManage: canManage,
      canEditBranding: canEditBranding,
      canManagePointsStore: canManagePointsStore,
      canUsePointsStorePos: canUsePointsStorePos,
      canViewPointsAnalytics: canViewPointsAnalytics,
      canResetPointsStore: canResetPointsStore,
      canUseManualBonus: canUseManualBonus,
      featureRegistry: featureRegistry,
      featureFlags: featureFlags,
    );
    final primaryItems = _primaryItems(visibleItems);
    final selectedSegment = _selectedSegment(location);
    final isMoreSelected = !_primarySegments.contains(selectedSegment);
    final selectedIndex = primaryItems.indexWhere(
      (item) => item.segment == selectedSegment,
    );
    final navigationIndex = selectedIndex >= 0
        ? selectedIndex
        : primaryItems.length;
    final isFullScreenFlow = _isFullScreenFlow(location, serviceId);
    final isNotebookStudentFlow = location.startsWith(
      '/service/$serviceId/spiritual-notebook/student/',
    );
    final isMobile = context.isMobile;
    final isTablet = context.isTablet;
    final isDesktop = context.isDesktop;

    void go(String segment) {
      context.go('/service/$serviceId/$segment');
    }
    void switchService() => context.go(isSuperAdmin ? '/admin' : '/session');
    Future<void> logout() async {
      await signOutAndGoToLogin(ref, context);
    }

    void openMore() => _showMoreSheet(
      context,
      visibleItems: visibleItems,
      canSwitchService: canSwitchService,
      switchServiceLabel: isSuperAdmin ? 'اختيار خدمة أخرى' : 'تغيير الخدمة',
      onNavigate: go,
      onSwitchService: switchService,
      onLogout: logout,
    );

    final content = Column(
      children: [
        if (!isNotebookStudentFlow)
          SafeArea(
            bottom: false,
            child: _ShellTopBar(
              title: pageTitle,
              showSyncBadge: !isDesktop,
              onSyncTap: () => context.go('/sync'),
              onHelpTap: () => context.go('/service/$serviceId/help'),
            ),
          ),
        Expanded(
          child: TourRoleScope(
            role: isSuperAdmin ? 'super_admin' : (role ?? 'authenticated'),
            child: _buildScreenTourHost(
              location: location,
              serviceId: serviceId,
              role: isSuperAdmin ? 'super_admin' : (role ?? 'authenticated'),
              roleReady: isSuperAdmin || profileValue.hasValue,
              canAddStudents:
                  isSuperAdmin || (profile != null && profile.isActive),
              featureRegistry: featureRegistry,
              featureFlags: featureFlags,
              child: child,
            ),
          ),
        ),
      ],
    );

    // Shell targets live in the parent registry; routed pages can nest their own.
    return TourRegistryScope(
      child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      resizeToAvoidBottomInset: true,
      body: Row(
        children: [
          if (isDesktop)
            TourTarget(
              id: ShellTourIds.navigation,
              child: _DesktopSidebar(
              location: location,
              profileName: displayName,
              profileRole: isSuperAdmin ? 'system_admin' : profile?.role,
              items: visibleItems,
              canSwitchService: canSwitchService,
              switchServiceLabel: isSuperAdmin
                  ? 'اختيار خدمة أخرى'
                  : 'تغيير الخدمة',
              onNavigate: go,
              onSwitchService: switchService,
              onLogout: logout,
              onSyncTap: () => context.go('/sync'),
              ),
            ),
          if (isTablet)
            SafeArea(
              child: TourTarget(
                id: ShellTourIds.navigation,
                child: _TabletNavigationRail(
                  items: primaryItems,
                  selectedIndex: navigationIndex,
                  isMoreSelected: isMoreSelected,
                  onNavigate: (segment) =>
                      segment == 'more' ? openMore() : go(segment),
                ),
              ),
            ),
          Expanded(child: content),
        ],
      ),
      bottomNavigationBar:
          isMobile &&
              !isFullScreenFlow &&
              MediaQuery.viewInsetsOf(context).bottom == 0
          ? SafeArea(
              top: false,
              child: TourTarget(
                id: ShellTourIds.navigation,
                child: _MobileNavigationBar(
                  items: primaryItems,
                  selectedIndex: navigationIndex,
                  isMoreSelected: isMoreSelected,
                  onNavigate: (segment) =>
                      segment == 'more' ? openMore() : go(segment),
                  followUpCount: _followUpCount(ref, serviceId),
                ),
              ),
            )
          : null,
      ),
    );
  }

  List<_NavItem> _visibleItems(
    String? role, {
    required bool isSuperAdmin,
    required bool canManage,
    required bool canEditBranding,
    required bool canManagePointsStore,
    required bool canUsePointsStorePos,
    required bool canViewPointsAnalytics,
    required bool canResetPointsStore,
    required bool canUseManualBonus,
    required ServiceFeatureRegistry featureRegistry,
    required ServiceFeatureSnapshot featureFlags,
  }) {
    return _items.where((item) {
      final moduleKey = featureRegistry.featureForNavSegment(item.segment);
      if (moduleKey != null &&
          !featureFlags.isEnabled(moduleKey, featureRegistry)) {
        return false;
      }
      if (item.segment == 'settings/branding') return canEditBranding;
      if (item.segment == 'settings/points-store/operators') {
        return canManagePointsStore;
      }
      if (item.segment == 'points-store/pos') return canUsePointsStorePos;
      if (item.segment == 'points-store/analytics') return canViewPointsAnalytics;
      if (item.segment == 'points-store/cards') return canViewPointsAnalytics;
      if (item.segment == 'points-store/season-reset') return canResetPointsStore;
      if (item.segment == 'bonus-points') {
        return shouldShowBonusPointsNavItem(
          featureFlags: featureFlags,
          featureRegistry: featureRegistry,
          hasRoleAccess: canUseManualBonus,
        );
      }
      if (item.segment == 'settings') {
        return isSuperAdmin ||
            role == 'overall_leader' ||
            role == 'overall_helper';
      }
      if (item.segment == 'my-settings') return true;
      if (item.segment == 'servants' ||
          item.segment == 'export' ||
          item.segment == 'graduation') {
        return canManage;
      }
      if (item.segment == 'reports') {
        return isSuperAdmin ||
            canManage ||
            role == 'stage_leader' ||
            role == 'class_leader';
      }
      return true;
    }).toList();
  }

  List<_NavItem> _primaryItems(List<_NavItem> visibleItems) {
    final bySegment = {for (final item in visibleItems) item.segment: item};
    return [
      for (final segment in _primarySegments)
        if (bySegment.containsKey(segment)) bySegment[segment]!,
    ];
  }

  String _selectedSegment(String path) {
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    if (segments.length < 3 || segments[0] != 'service') return 'more';
    final section = segments[2];
    if (path.endsWith('/settings/branding')) return 'settings/branding';
    if (path.endsWith('/settings/points-store/operators')) {
      return 'settings/points-store/operators';
    }
    if (path.endsWith('/points-store/pos')) return 'points-store/pos';
    if (path.endsWith('/points-store/analytics')) return 'points-store/analytics';
    if (path.endsWith('/points-store/season-reset')) return 'points-store/season-reset';
    if (path.endsWith('/points-store/cards')) return 'points-store/cards';
    if (path.endsWith('/bonus-points')) return 'bonus-points';
    return switch (section) {
      'dashboard' || 'stage' => 'dashboard',
      'attendance' => 'attendance',
      'students' => 'students',
      'follow-up' => 'follow-up',
      'help' => 'help',
      _ => 'more',
    };
  }

  String _pageTitle(String path) {
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    if (path.contains('/attendance/session/')) return 'تسجيل الحضور';
    if (path.endsWith('/settings/branding')) return 'بيانات الخدمة';
    if (path.endsWith('/settings/points-store/operators')) return 'متجر النقاط';
    if (path.endsWith('/points-store/pos')) return 'نقطة البيع';
    if (path.endsWith('/points-store/analytics')) return 'تحليلات النقاط';
    if (path.endsWith('/points-store/season-reset')) return 'إعادة تعيين نقاط الموسم';
    if (path.endsWith('/points-store/cards')) return 'بطاقات النقاط';
    if (path.endsWith('/bonus-points')) return 'مكافآت إضافية';
    if (path.endsWith('/settings/structure')) return 'المراحل والفصول';
    if (path.endsWith('/settings/system')) return 'إعدادات النظام';
    if (path.endsWith('/settings/meetings')) return 'مواعيد الاجتماعات';
    if (path.contains('/spiritual-notebook/student/')) return 'النوتة الروحية';
    final section = segments.length > 2 ? segments[2] : null;
    return switch (section) {
      'dashboard' => 'الرئيسية',
      'stage' => 'المرحلة والفصل',
      'students' => 'التلاميذ',
      'spiritual-notebook' => 'النوتة الروحية',
      'attendance' => 'الحضور',
      'follow-up' => 'المتابعة',
      'reports' => 'التقارير',
      'prep' => 'تحضيري',
      'servants' => 'الخدام',
      'export' => 'التصدير',
      'graduation' => 'التخرج',
      'settings' => 'إعدادات الخدمة',
      'my-settings' => 'حسابي',
      'help' => 'المساعدة',
      _ => 'إدارة الخدمة',
    };
  }

  int? _followUpCount(WidgetRef ref, String serviceId) {
    final provider = followUpStudentItemsProvider(serviceId);
    // Do not kick off the expensive aggregate query just to paint a badge.
    // Reuse the result only when the existing Follow-up screen/provider has
    // already initialized it in this ProviderContainer.
    if (!ref.exists(provider)) return null;
    final data = ref.read(provider).asData?.value;
    if (data == null) return null;
    return data.where((item) => item.needsFollowUp).length;
  }

  void _showMoreSheet(
    BuildContext context, {
    required List<_NavItem> visibleItems,
    required bool canSwitchService,
    required String switchServiceLabel,
    required ValueChanged<String> onNavigate,
    required VoidCallback onSwitchService,
    required VoidCallback onLogout,
  }) {
    final visible = {for (final item in visibleItems) item.segment: item};
    final serviceItems = [
      visible['prep'],
      visible['spiritual-notebook'],
      visible['reports'],
      visible['help'],
    ].whereType<_NavItem>().toList();
    final managementItems = [
      visible['servants'],
      visible['export'],
      visible['graduation'],
      visible['settings'],
      visible['settings/branding'],
      visible['settings/points-store/operators'],
      visible['points-store/analytics'],
      visible['points-store/season-reset'],
      visible['points-store/cards'],
      visible['points-store/pos'],
      visible['bonus-points'],
    ].whereType<_NavItem>().toList();
    final accountItems = [
      visible['my-settings'],
    ].whereType<_NavItem>().toList();
    final scheme = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.bottomSheet),
        ),
      ),
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.lg + media.viewInsets.bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
              child: ListView(
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.md,
                      bottom: AppSpacing.sm,
                    ),
                    child: Text(
                      'المزيد',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _MoreSection(
                    title: 'الخدمة',
                    items: serviceItems,
                    onNavigate: onNavigate,
                  ),
                  _MoreSection(
                    title: 'الإدارة',
                    items: managementItems,
                    onNavigate: onNavigate,
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.md,
                      bottom: AppSpacing.xs,
                    ),
                    child: Text(
                      'الحساب',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final item in accountItems)
                    ListTile(
                      key: Key('nav_more_${item.segment}'),
                      minTileHeight: 52,
                      minVerticalPadding: AppSpacing.sm,
                      leading: Icon(item.icon),
                      title: Text(
                        item.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        onNavigate(item.segment);
                      },
                    ),
                  if (canSwitchService)
                    ListTile(
                      key: const Key('nav_switch_service'),
                      minTileHeight: 52,
                      minVerticalPadding: AppSpacing.sm,
                      leading: const Icon(Icons.swap_horiz_rounded),
                      title: Text(
                        switchServiceLabel,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        onSwitchService();
                      },
                    ),
                  const Divider(height: AppSpacing.md),
                  ListTile(
                    key: const Key('nav_logout'),
                    minTileHeight: 52,
                    minVerticalPadding: AppSpacing.sm,
                    leading: Icon(Icons.logout_rounded, color: scheme.error),
                    title: Text(
                      'تسجيل الخروج',
                      style: TextStyle(
                        fontSize: 15,
                        color: scheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onLogout();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MobileNavigationBar extends StatelessWidget {
  const _MobileNavigationBar({
    required this.items,
    required this.selectedIndex,
    required this.isMoreSelected,
    required this.onNavigate,
    required this.followUpCount,
  });

  final List<_NavItem> items;
  final int selectedIndex;
  final bool isMoreSelected;
  final ValueChanged<String> onNavigate;
  final int? followUpCount;

  @override
  Widget build(BuildContext context) {
    final destinations = [
      for (final item in items)
        NavigationDestination(
          key: Key('nav_tab_${item.segment}'),
          icon: _DestinationIcon(
            icon: item.icon,
            badgeCount: item.segment == 'follow-up' ? followUpCount : null,
          ),
          selectedIcon: _DestinationIcon(
            icon: item.icon,
            badgeCount: item.segment == 'follow-up' ? followUpCount : null,
          ),
          label: AppShell._primaryLabels[item.segment] ?? item.label,
        ),
      const NavigationDestination(
        key: Key('nav_tab_more'),
        icon: TourTarget(
          id: ShellTourIds.moreButton,
          child: Icon(Icons.more_horiz_rounded),
        ),
        selectedIcon: Icon(Icons.more_horiz_rounded),
        label: 'المزيد',
      ),
    ];

    return NavigationBar(
      key: const Key('app_shell_bottom_navigation'),
      selectedIndex: isMoreSelected ? items.length : selectedIndex,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (index) {
        if (index == items.length) {
          onNavigate('more');
        } else {
          onNavigate(items[index].segment);
        }
      },
      destinations: destinations,
    );
  }
}

class _TabletNavigationRail extends StatelessWidget {
  const _TabletNavigationRail({
    required this.items,
    required this.selectedIndex,
    required this.isMoreSelected,
    required this.onNavigate,
  });

  final List<_NavItem> items;
  final int selectedIndex;
  final bool isMoreSelected;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      key: const Key('app_shell_navigation_rail'),
      labelType: NavigationRailLabelType.all,
      selectedIndex: isMoreSelected ? items.length : selectedIndex,
      onDestinationSelected: (index) {
        if (index == items.length) {
          onNavigate('more');
        } else {
          onNavigate(items[index].segment);
        }
      },
      destinations: [
        for (final item in items)
          NavigationRailDestination(
            icon: Icon(item.icon, key: Key('nav_tab_${item.segment}')),
            selectedIcon: Icon(item.icon),
            label: Text(AppShell._primaryLabels[item.segment] ?? item.label),
          ),
        const NavigationRailDestination(
          icon: TourTarget(
            id: ShellTourIds.moreButton,
            child: Icon(Icons.more_horiz_rounded),
          ),
          selectedIcon: Icon(Icons.more_horiz_rounded),
          label: Text('المزيد'),
        ),
      ],
    );
  }
}

class _DestinationIcon extends StatelessWidget {
  const _DestinationIcon({required this.icon, this.badgeCount});

  final IconData icon;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(icon);
    if (badgeCount == null || badgeCount == 0) return iconWidget;
    return Badge(
      label: Text(badgeCount! > 99 ? '99+' : '$badgeCount'),
      child: iconWidget,
    );
  }
}

class _ShellTopBar extends StatefulWidget {
  const _ShellTopBar({
    required this.title,
    required this.showSyncBadge,
    required this.onSyncTap,
    required this.onHelpTap,
  });

  final String title;
  final bool showSyncBadge;
  final VoidCallback onSyncTap;
  final VoidCallback onHelpTap;

  @override
  State<_ShellTopBar> createState() => _ShellTopBarState();
}

class _ShellTopBarState extends State<_ShellTopBar> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          TourTarget(
            id: ShellTourIds.helpButton,
            child: PopupMenuButton<String>(
              key: const Key('app_shell_help_button'),
            tooltip: 'المساعدة',
            icon: const Icon(Icons.help_outline_rounded),
            onSelected: (value) async {
              if (value == 'help') {
                widget.onHelpTap();
              } else if (value == 'tour') {
                final runtime = TourRuntimeScope.maybeOf(context);
                if (runtime == null) return;
                final replayed = await runtime.replayCurrentScreen();
                if (!replayed && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('لا توجد جولة متاحة لهذه الشاشة حالياً.'),
                    ),
                  );
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'tour',
                child: Row(
                  children: [
                    Icon(Icons.explore_outlined, size: 20),
                    SizedBox(width: 8),
                    Text('جولة هذه الشاشة'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'help',
                child: Row(
                  children: [
                    Icon(Icons.help_outline_rounded, size: 20),
                    SizedBox(width: 8),
                    Text('مركز المساعدة'),
                  ],
                ),
              ),
            ],
            ),
          ),
          if (widget.showSyncBadge) ...[
            const SizedBox(width: AppSpacing.sm),
            _ShellSyncBadge(onTap: widget.onSyncTap),
          ],
        ],
      ),
    );
  }
}

class _ShellSyncBadge extends ConsumerStatefulWidget {
  const _ShellSyncBadge({required this.onTap});

  final VoidCallback onTap;

  @override
  ConsumerState<_ShellSyncBadge> createState() => _ShellSyncBadgeState();
}

class _ShellSyncBadgeState extends ConsumerState<_ShellSyncBadge> {
  Stream<int>? _pendingStream;
  Stream<int>? _conflictStream;
  SyncQueueRepository? _lastQueue;

  void _updateStreams(SyncQueueRepository queue) {
    if (_lastQueue != queue) {
      _lastQueue = queue;
      _pendingStream = queue.watchCountByStatus('pending');
      _conflictStream = queue.watchCountByStatus('conflict');
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(syncQueueRepositoryProvider);
    _updateStreams(queue);
    return StreamBuilder<int>(
      stream: _pendingStream,
      builder: (context, pendingSnapshot) {
        return StreamBuilder<int>(
          stream: _conflictStream,
          builder: (context, conflictSnapshot) {
            final pending = pendingSnapshot.data ?? 0;
            final conflicts = conflictSnapshot.data ?? 0;
            final state = conflicts > 0
                ? SyncState.conflict
                : pending > 0
                ? SyncState.pending
                : SyncState.synced;
            return SyncBadge(state: state, count: pending, onTap: widget.onTap);
          },
        );
      },
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.location,
    required this.profileName,
    required this.profileRole,
    required this.items,
    required this.canSwitchService,
    required this.switchServiceLabel,
    required this.onNavigate,
    required this.onSwitchService,
    required this.onLogout,
    required this.onSyncTap,
  });

  final String location;
  final String? profileName;
  final String? profileRole;
  final List<_NavItem> items;
  final bool canSwitchService;
  final String switchServiceLabel;
  final ValueChanged<String> onNavigate;
  final VoidCallback onSwitchService;
  final VoidCallback onLogout;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('app_shell_desktop_sidebar'),
      width: 288,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(left: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    child: Icon(
                      Icons.church_rounded,
                      color: scheme.onPrimary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'خدمة تلاميذ المسيح',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'إدارة الخدمة الذكية',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'القائمة الرئيسية',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  for (final item in items)
                    _DesktopNavTile(
                      item: item,
                      selected: _isSelected(location, item.segment),
                      onTap: () => onNavigate(item.segment),
                    ),
                  if (canSwitchService)
                    _DesktopNavTile(
                      item: _NavItem(
                        switchServiceLabel,
                        Icons.swap_horiz_rounded,
                        'switch_service',
                      ),
                      selected: false,
                      onTap: onSwitchService,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'حالة النظام',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: _ShellSyncBadge(onTap: onSyncTap),
            ),
            _SidebarAccount(
              profileName: profileName,
              profileRole: profileRole,
              onLogout: onLogout,
            ),
          ],
        ),
      ),
    );
  }

  bool _isSelected(String path, String segment) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    final current = parts.length > 2 ? parts[2] : '';
    if (segment.startsWith('settings/')) return path.endsWith('/$segment');
    if (segment == 'points-store/pos') return path.endsWith('/points-store/pos');
    if (segment == 'points-store/analytics') return path.endsWith('/points-store/analytics');
    if (segment == 'points-store/season-reset') return path.endsWith('/points-store/season-reset');
    if (segment == 'points-store/cards') return path.endsWith('/points-store/cards');
    if (segment == 'dashboard') {
      return current == 'dashboard' || current == 'stage';
    }
    return current == segment;
  }
}

class _SidebarAccount extends StatelessWidget {
  const _SidebarAccount({
    required this.profileName,
    required this.profileRole,
    required this.onLogout,
  });

  final String? profileName;
  final String? profileRole;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      margin: const EdgeInsets.all(AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      color: scheme.surfaceContainerLow,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            child: Text(
              (profileName?.trim().isNotEmpty ?? false)
                  ? profileName!.trim().substring(0, 1)
                  : 'خ',
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profileName ?? 'حساب الخدمة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  formatRoleLabel(profileRole),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('nav_logout'),
            tooltip: 'تسجيل الخروج',
            onPressed: onLogout,
            icon: Icon(Icons.logout_rounded, color: scheme.error),
          ),
        ],
      ),
    );
  }
}

class _DesktopNavTile extends StatelessWidget {
  const _DesktopNavTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          key: Key('nav_${item.segment}'),
          minVerticalPadding: AppSpacing.sm,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          selected: selected,
          selectedTileColor: scheme.primaryContainer,
          selectedColor: scheme.onPrimaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          leading: Icon(item.icon),
          title: Text(item.label),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _MoreSection extends StatelessWidget {
  const _MoreSection({
    required this.title,
    required this.items,
    required this.onNavigate,
  });

  final String title;
  final List<_NavItem> items;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.md,
              bottom: AppSpacing.xs,
            ),
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final item in items)
            ListTile(
              key: Key('nav_more_${item.segment}'),
              minTileHeight: 52,
              minVerticalPadding: AppSpacing.sm,
              leading: Icon(item.icon),
              title: Text(
                item.label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                onNavigate(item.segment);
              },
            ),
        ],
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.segment);

  final String label;
  final IconData icon;
  final String segment;
}
