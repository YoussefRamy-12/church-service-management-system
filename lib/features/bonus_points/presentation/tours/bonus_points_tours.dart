import 'package:church_service_management_system/core/tour/tour.dart';

abstract final class BonusPointsTourIds {
  static const studentSearch = 'bonus-points-student-search';
  static const awardForm = 'bonus-points-award-form';
  static const history = 'bonus-points-history';
  static const settings = 'bonus-points-settings';
}

const bonusPointsTour = ScreenTour(
  screenId: 'bonus_points',
  steps: [
    TourStepDef(
      targetId: BonusPointsTourIds.studentSearch,
      titleAr: 'اختيار التلميذ',
      bodyAr: 'ابحث عن التلميذ المسجل في الخدمة ثم اختره لعرض سجل مكافآته.',
      expectedKind: TourTargetKind.field,
    ),
    TourStepDef(
      targetId: BonusPointsTourIds.awardForm,
      titleAr: 'تسجيل مكافأة',
      bodyAr: 'أدخل عدد النقاط وسبب المكافأة، ثم سجّل العملية مرة واحدة.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: BonusPointsTourIds.history,
      titleAr: 'سجل المكافآت',
      bodyAr: 'راجع المكافآت السابقة وحالتها، ويمكن للمسؤول عكس المكافأة بسبب واضح.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: BonusPointsTourIds.settings,
      titleAr: 'إعدادات المكافآت',
      bodyAr: 'يحدد أمين الخدمة الأدوار المسموح لها والحد الأقصى لكل مكافأة.',
      expectedKind: TourTargetKind.card,
      permissionPredicate: () => true,
    ),
  ],
);
