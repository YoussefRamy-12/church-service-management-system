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

/// Guided tour for [ServiceSettingsPage], matching its page access gate.
final serviceSettingsTour = ScreenTour(
  screenId: 'service_settings',
  rolePredicate: (role) => role == 'super_admin' || role == 'overall_leader',
  steps: const [
    TourStepDef(
      targetId: ServiceSettingsTourIds.serviceSettingsOverview,
      titleAr: 'إعدادات الخدمة',
      bodyAr: 'من هنا يمكنك ضبط فترات التقارير وتفضيلات الخدمة العامة.',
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
      titleAr: 'إعدادات الهيكل',
      bodyAr: 'أضف وعدّل المراحل والفصول الخاصة بالخدمة من هذه الصفحة.',
    ),
  ],
);

/// Guided tour for [ServiceBrandingPage].
const serviceBrandingTour = ScreenTour(
  screenId: 'service_branding',
  steps: [
    TourStepDef(
      targetId: ServiceSettingsTourIds.brandingForm,
      titleAr: 'بيانات الخدمة والشعار',
      bodyAr: 'حدّث اسم الخدمة وشعارها وألوانها الظاهرة في التطبيق والتقارير.',
    ),
  ],
);

/// Guided tour for [SystemSettingsPage].
const systemSettingsTour = ScreenTour(
  screenId: 'system_settings',
  steps: [
    TourStepDef(
      targetId: ServiceSettingsTourIds.systemSettingsOverview,
      titleAr: 'إعدادات النظام',
      bodyAr: 'استعرض بيانات حسابك، إعدادات المزامنة، والمظهر العام للتطبيق.',
    ),
  ],
);
