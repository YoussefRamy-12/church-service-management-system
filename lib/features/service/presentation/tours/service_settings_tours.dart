import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across service & system settings pages.
abstract final class ServiceSettingsTourIds {
  // ServiceSettingsPage
  static const serviceSettingsOverview = 'service-settings-overview';
  static const serviceThemeToggle = 'service-settings-theme-toggle';
  static const serviceMeetingsButton = 'service-settings-meetings-button';

  // StructureSettingsPage
  static const structureOverview = 'structure-settings-overview';
  static const structureRefreshButton = 'structure-settings-refresh-button';
  static const structureFirstStage = 'structure-settings-first-stage';

  // ServiceBrandingPage
  static const brandingForm = 'service-branding-form';
  static const brandingNameField = 'service-branding-name-field';
  static const brandingSaveButton = 'service-branding-save-button';

  // SystemSettingsPage
  static const systemSettingsOverview = 'system-settings-overview';
  static const systemSyncCenterTile = 'system-settings-sync-center';
  static const systemConflictsTile = 'system-settings-conflicts';
}

/// Guided tour for [ServiceSettingsPage], matching its page access gate.
final serviceSettingsTour = ScreenTour(
  screenId: 'service_settings',
  rolePredicate: (role) => role == 'super_admin' || role == 'overall_leader',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.serviceSettingsOverview,
      titleAr: 'إعدادات الخدمة',
      bodyAr: 'من هنا يمكنك ضبط المظهر وتفضيلات الخدمة العامة.',
      expectedLabel: 'إعدادات الخدمة',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.serviceThemeToggle,
      titleAr: 'الوضع الليلي',
      bodyAr: 'بدّل بين الوضع النهاري والوضع الليلي للواجهة.',
      expectedKind: TourTargetKind.listRow,
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.serviceMeetingsButton,
      titleAr: 'مواعيد الاجتماعات',
      bodyAr: 'افتح إعدادات الاجتماعات المتعددة لضبط أسمائها وأوقاتها.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'إدارة الاجتماعات المتعددة',
    ),
  ],
);

/// Only roles admitted by [StructureSettingsPage]'s management gate.
bool _canManageStructureTour(String role) =>
    role == 'super_admin' ||
    role == 'overall_leader' ||
    role == 'overall_helper';

/// Guided tour for [StructureSettingsPage].
const structureSettingsTour = ScreenTour(
  rolePredicate: _canManageStructureTour,
  screenId: 'structure_settings',
  steps: [
    TourStepDef(
      targetId: ServiceSettingsTourIds.structureOverview,
      titleAr: 'إضافة مرحلة',
      bodyAr: 'اضغط هنا لإضافة مرحلة جديدة إلى هيكل الخدمة.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'إضافة مرحلة',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.structureFirstStage,
      titleAr: 'المراحل والفصول',
      bodyAr: 'اضغط على أي مرحلة لعرض الفصول التابعة لها أو تعديلها.',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.structureRefreshButton,
      titleAr: 'تحديث الهيكل',
      bodyAr: 'اضغط هنا لتحديث قائمة المراحل والفصول.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث',
    ),
  ],
);

/// Guided tour for [ServiceBrandingPage].
const serviceBrandingTour = ScreenTour(
  screenId: 'service_branding',
  steps: [
    TourStepDef(
      targetId: ServiceSettingsTourIds.brandingForm,
      titleAr: 'اختيار الشعار',
      bodyAr: 'ارفع شعار الخدمة ليظهر في الواجهة والتقارير.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'اختيار شعار',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.brandingNameField,
      titleAr: 'اسم الخدمة',
      bodyAr: 'عدّل اسم الخدمة بالعربية كما يظهر لجميع الخدام.',
      expectedKind: TourTargetKind.field,
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.brandingSaveButton,
      titleAr: 'حفظ التغييرات',
      bodyAr: 'اضغط هنا لحفظ الشعار والألوان وبيانات الخدمة.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'حفظ التغييرات',
    ),
  ],
);

/// Guided tour for [SystemSettingsPage].
const systemSettingsTour = ScreenTour(
  screenId: 'system_settings',
  steps: [
    TourStepDef(
      targetId: ServiceSettingsTourIds.systemSettingsOverview,
      titleAr: 'معلومات الحساب',
      bodyAr: 'استعرض دورك الحالي ومعرّف الحساب والخدمة.',
      expectedKind: TourTargetKind.listRow,
      expectedLabel: 'الدور',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.systemSyncCenterTile,
      titleAr: 'مركز المزامنة',
      bodyAr: 'تابع حالة الاتصال والتغييرات المعلقة للمزامنة.',
      expectedKind: TourTargetKind.listRow,
      expectedLabel: 'مركز المزامنة',
    ),
    TourStepDef(
      targetId: ServiceSettingsTourIds.systemConflictsTile,
      titleAr: 'تعارضات البيانات',
      bodyAr: 'راجع أي تعارضات أثناء المزامنة واتخذ قراراً بشأنها.',
      expectedKind: TourTargetKind.listRow,
      expectedLabel: 'تعارضات البيانات',
    ),
  ],
);
