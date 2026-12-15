import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets in [GlobalSettingsPage].
abstract final class AccountSettingsTourIds {
  static const themeFontControls = 'account-settings-theme-font';
  static const autoToursSwitch = 'account-settings-auto-tours';
  static const profileCard = 'account-settings-profile-card';
}

/// Guided tour for [GlobalSettingsPage].
const accountSettingsTour = ScreenTour(
  screenId: 'account_settings',
  steps: [
    TourStepDef(
      targetId: AccountSettingsTourIds.themeFontControls,
      titleAr: 'المظهر وحجم الخط',
      bodyAr: 'اختر وضع الألوان وحجم الخط المناسبين لك.',
    ),
    TourStepDef(
      targetId: AccountSettingsTourIds.autoToursSwitch,
      titleAr: 'الجولات التلقائية',
      bodyAr: 'فعّل أو أوقف ظهور الجولات التعريفية تلقائياً عند فتح الشاشات.',
    ),
    TourStepDef(
      targetId: AccountSettingsTourIds.profileCard,
      titleAr: 'الملف الشخصي',
      bodyAr: 'راجع بياناتك الشخصية وحدّث الاسم أو رقم الهاتف.',
    ),
  ],
);
