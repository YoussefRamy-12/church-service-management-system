import 'package:church_service_management_system/core/auth/servant_role_normalization.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

/// Target IDs for [TourTarget] widgets on the service dashboard and shell.
abstract final class DashboardTourIds {
  static const serviceIdentity = 'dashboard-service-identity';
  static const studentMetrics = 'dashboard-student-metrics';
  static const quickActions = 'dashboard-quick-actions';
  static const stagesOverview = 'dashboard-stages-overview';
  static const reportsShortcut = 'dashboard-reports-shortcut';
  static const servantsShortcut = 'dashboard-servants-shortcut';
  static const followUpShortcut = 'dashboard-follow-up-shortcut';
  static const assignedClass = 'dashboard-assigned-class';
  static const studentsOverview = 'dashboard-students-overview';
  static const moreMenu = 'shell-more-menu';
  static const serviceSettings = 'shell-service-settings';
  static const serviceBranding = 'shell-service-branding';
  static const stageHeader = 'stage-dashboard-header';
  static const stageSummary = 'stage-dashboard-summary';
  static const stageClassList = 'stage-dashboard-class-list';
  static const classSummary = 'class-dashboard-summary';
  static const classAttendance = 'class-dashboard-attendance';
  static const classStudents = 'class-dashboard-students';
}

/// Returns `true` if [role] has a dashboard tour.
bool hasDashboardTourForRole(String role) =>
    dashboardTourForRole(role) != null;

/// Returns the [ScreenTour] definition for the service dashboard for [role].
ScreenTour? dashboardTourForRole(String role) {
  final normalized = normalizeServantRole(role);
  return switch (normalized) {
    'super_admin' => _superAdminTour,
    'overall_leader' => _overallLeaderTour,
    'overall_helper' => _overallHelperTour,
    'stage_leader' => _stageLeaderTour,
    'class_leader' => _classLeaderTour,
    'class_servant' => _classServantTour,
    _ => null,
  };
}


final _superAdminTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => r == 'super_admin',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.serviceIdentity,
      titleAr: 'الخدمة الحالية',
      bodyAr: 'هنا تظهر هوية الخدمة التي تديرها من حساب مسؤول النظام.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentMetrics,
      titleAr: 'ملخص الأرقام',
      bodyAr: 'تابع أعداد المخدومين وحالات الاعتماد في لمحة سريعة.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
    TourStepDef(
      targetId: DashboardTourIds.stagesOverview,
      titleAr: 'المراحل والفصول',
      bodyAr: 'استعرض المراحل والفصول التابعة للخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.listRow,
    ),
  ],
);

final _overallLeaderTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => normalizeServantRole(r) == 'overall_leader',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.serviceIdentity,
      titleAr: 'هوية الخدمة',
      bodyAr: 'هنا يظهر اسم الخدمة الحالية ودورك كأمين عام للخدمة.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentMetrics,
      titleAr: 'ملخص الأرقام',
      bodyAr: 'إجمالي المخدومين وحالات الاعتماد في لمحة سريعة.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
    TourStepDef(
      targetId: DashboardTourIds.stagesOverview,
      titleAr: 'المراحل والفصول',
      bodyAr: 'تصفح المراحل والفصول التابعة للخدمة وادخل إلى تفاصيل أي فصل.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.listRow,
    ),
  ],
);

final _overallHelperTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => normalizeServantRole(r) == 'overall_helper',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.serviceIdentity,
      titleAr: 'هوية الخدمة',
      bodyAr: 'هنا يظهر اسم الخدمة الحالية ودورك كمساعد أمين الخدمة.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentMetrics,
      titleAr: 'ملخص الأرقام',
      bodyAr: 'متابعة أعداد المخدومين وحالات الاعتماد في الخدمة.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
    TourStepDef(
      targetId: DashboardTourIds.stagesOverview,
      titleAr: 'المراحل والفصول',
      bodyAr: 'استعرض المراحل والفصول وتابع حالة كل فصل.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.listRow,
    ),
  ],
);

final _stageLeaderTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => normalizeServantRole(r) == 'stage_leader',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.serviceIdentity,
      titleAr: 'المرحلة الحالية',
      bodyAr: 'هنا يظهر اسم الخدمة ودورك كأمين مرحلة.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentMetrics,
      titleAr: 'أرقام المرحلة',
      bodyAr: 'ملخص المخدومين وحالات الاعتماد في مرحلتك.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
    TourStepDef(
      targetId: DashboardTourIds.stagesOverview,
      titleAr: 'فصول المرحلة',
      bodyAr: 'ادخل إلى أي فصل في مرحلتك لمتابعة مخدوميه.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.listRow,
    ),
  ],
);

final _classLeaderTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => normalizeServantRole(r) == 'class_leader',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.assignedClass,
      titleAr: 'فصلك المخصص',
      bodyAr: 'هنا يظهر الفصل المسؤول عنه ورابط الدخول للوحته.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.listRow,
      expectedLabel: 'فصلك',
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentsOverview,
      titleAr: 'مخدومو الفصل',
      bodyAr: 'نظرة سريعة على مخدومي فصلك وبياناتهم.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
  ],
);

final _classServantTour = ScreenTour(
  screenId: 'dashboard',
  rolePredicate: (r) => normalizeServantRole(r) == 'class_servant',
  steps: const [
    TourStepDef(
      targetId: DashboardTourIds.assignedClass,
      titleAr: 'فصلك',
      bodyAr: 'هنا يظهر الفصل الذي تخدم فيه ورابط الدخول للوحته.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.listRow,
      expectedLabel: 'فصلك',
    ),
    TourStepDef(
      targetId: DashboardTourIds.studentsOverview,
      titleAr: 'مخدومو فصلك',
      bodyAr: 'استعرض بيانات مخدومي فصلك وتواصل معهم.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.quickActions,
      titleAr: 'إجراءات سريعة',
      bodyAr: 'استخدم الاختصارات المتاحة للوصول إلى الإجراءات الأساسية في الخدمة.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'التلاميذ',
    ),
  ],
);

/// Guided tour for [StageDashboardPage].
const stageDashboardTour = ScreenTour(
  screenId: 'stage_dashboard',
  steps: [
    TourStepDef(
      targetId: DashboardTourIds.stageHeader,
      titleAr: 'عنوان المرحلة',
      bodyAr: 'يعرض اسم المرحلة الحالية التي تستعرض فصولها.',
      align: ContentAlign.bottom,
    ),
    TourStepDef(
      targetId: DashboardTourIds.stageSummary,
      titleAr: 'ملخص المرحلة',
      bodyAr: 'يعرض إجمالي الفصول التابعة لهذه المرحلة.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
      expectedLabel: 'الفصول',
    ),
    TourStepDef(
      targetId: DashboardTourIds.stageClassList,
      titleAr: 'فصول المرحلة',
      bodyAr: 'اختر أي فصل للانتقال إلى لوحته وإدارة تلاميذه.',
      align: ContentAlign.top,
      expectedKind: TourTargetKind.listRow,
    ),
  ],
);

/// Guided tour for [ClassDashboardPage].
const classDashboardTour = ScreenTour(
  screenId: 'class_dashboard',
  steps: [
    TourStepDef(
      targetId: DashboardTourIds.classSummary,
      titleAr: 'ملخص الفصل',
      bodyAr: 'يعرض إجمالي التلاميذ المسجلين في هذا الفصل.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.card,
      expectedLabel: 'إجمالي التلاميذ',
    ),
    TourStepDef(
      targetId: DashboardTourIds.classAttendance,
      titleAr: 'تسجيل الحضور',
      bodyAr: 'ابدأ تسجيل حضور الاجتماع لهذا الفصل مباشرة.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'تسجيل الحضور',
    ),
    TourStepDef(
      targetId: DashboardTourIds.classStudents,
      titleAr: 'قائمة التلاميذ',
      bodyAr: 'استعرض تلاميذ الفصل وبياناتهم ومتابعتهم.',
      align: ContentAlign.bottom,
      expectedKind: TourTargetKind.button,
      expectedLabel: 'عرض قائمة التلاميذ',
    ),
  ],
);
