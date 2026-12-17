import 'package:church_service_management_system/core/tour/tour.dart';

abstract final class BonusPointsTourIds {
  static const studentSearch = 'bonus-points-student-search';
  static const awardForm = 'bonus-points-award-form';
  static const history = 'bonus-points-history';
  static const settings = 'bonus-points-settings';
}

ScreenTour bonusPointsTourForRole(String role) {
  final canManage = role == 'overall_leader' ||
      role == 'overall_helper' ||
      role == 'super_admin';
  return ScreenTour(
    screenId: 'bonus_points',
    steps: [
      const TourStepDef(
        targetId: BonusPointsTourIds.studentSearch,
        titleAr: 'اختيار التلميذ',
        bodyAr: 'ابحث عن التلميذ النشط في الخدمة ثم اختره لعرض سجل مكافآته.',
        expectedKind: TourTargetKind.field,
      ),
      if (canManage)
        const TourStepDef(
          targetId: BonusPointsTourIds.settings,
          titleAr: 'إعدادات المكافآت',
          bodyAr: 'يحدد أمين الخدمة الأدوار المسموح لها والحد الأقصى لكل مكافأة.',
          expectedKind: TourTargetKind.card,
        ),
    ],
  );
}
