import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets in [AppShell].
abstract final class ShellTourIds {
  static const navigation = 'shell-navigation';
  static const moreButton = 'shell-more-button';
  static const helpButton = 'shell-help-button';
}

/// Guided tour for the main application shell.
const shellTour = ScreenTour(
  screenId: 'shell',
  steps: [
    TourStepDef(
      targetId: ShellTourIds.navigation,
      titleAr: 'التنقل الرئيسي',
      bodyAr: 'استخدم شريط التنقل للانتقال بين أقسام الخدمة الرئيسية.',
    ),
    TourStepDef(
      targetId: ShellTourIds.moreButton,
      titleAr: 'المزيد',
      bodyAr: 'اضغط هنا للوصول إلى الأقسام الإضافية والإعدادات.',
    ),
    TourStepDef(
      targetId: ShellTourIds.helpButton,
      titleAr: 'قائمة المساعدة',
      bodyAr: 'يمكنك فتح صفحة المساعدة أو إعادة تشغيل الجولة من هنا.',
    ),
  ],
);
