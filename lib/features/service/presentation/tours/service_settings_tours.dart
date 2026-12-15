import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across service & system settings pages.
abstract final class ServiceSettingsTourIds {
  // ServiceSettingsPage
  static const serviceSettingsOverview = 'service-settings-overview';

  // StructureSettingsPage
  static const structureOverview = 'structure-settings-overview';

  // ServiceBrandingPage
  static const brandingForm = 'service-branding-form';

  // SystemSettingsPage
  static const systemSettingsOverview = 'system-settings-overview';
}

/// Guided tour for [ServiceSettingsPage] (excluded for `overall_helper`).
final serviceSettingsTour = const ScreenTour(
  screenId: 'service_settings',
  rolePredicate: (role) => role != 'overall_helper',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.serviceSettingsOverview,
      titleAr: 'إعدادات الخدمة',
      bodyAr: 'من هنا يمكنك ضبط فترات التقارير وتفضيلات الخدمة العامة.',
    ),
  ],
);

/// Guided tour for [StructureSettingsPage].
final structureSettingsTour = const ScreenTour(
  screenId: 'structure_settings',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.structureOverview,
      titleAr: 'إعدادات الهيكل',
      bodyAr: 'أضف وعدّل المراحل والفصول الخاصة بالخدمة من هذه الصفحة.',
    ),
  ],
);

/// Guided tour for [ServiceBrandingPage].
final serviceBrandingTour = const ScreenTour(
  screenId: 'service_branding',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.brandingForm,
      titleAr: 'بيانات الخدمة والشعار',
      bodyAr: 'حدّث اسم الخدمة وشعارها وألوانها الظاهرة في التطبيق والتقارير.',
    ),
  ],
);

/// Guided tour for [SystemSettingsPage].
final systemSettingsTour = const ScreenTour(
  screenId: 'system_settings',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.systemSettingsOverview,
      titleAr: 'إعدادات النظام',
      bodyAr: 'استعرض بيانات حسابك، إعدادات المزامنة، والمظهر العام للتطبيق.',
    ),
  ],
);
