import 'package:church_service_management_system/core/tour/tour.dart';

class WeeklyPrepTourIds {
  WeeklyPrepTourIds._();

  static const viewSwitcher = 'weekly_prep_view_switcher';
  static const lessonCard = 'weekly_prep_lesson_card';
  static const checklist = 'weekly_prep_checklist';
  static const leadershipReview = 'weekly_prep_leadership_review';
}

final ScreenTour weeklyPrepTour = ScreenTour(
  screenId: 'weekly_prep',
  rolePredicate: (role) => true,
  steps: [
    const TourStepDef(
      targetId: WeeklyPrepTourIds.viewSwitcher,
      titleAr: 'التبديل بين العرضين',
      bodyAr: 'بدّل بين عرض الخادم وعرض القيادة لمتابعة التحضير.',
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.lessonCard,
      titleAr: 'الدرس الأسبوعي',
      bodyAr: 'يعرض عنوان الدرس والملفات المرفقة للأسبوع الحالي.',
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.checklist,
      titleAr: 'قائمة التحضير',
      bodyAr: 'علّم على خطوات التحضير المكتملة قبل موعد الخدمة.',
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.leadershipReview,
      titleAr: 'مراجعة التحضير',
      bodyAr: 'راجع حالة تحضير الخدام واعتمد الدروس من هنا.',
    ),
  ],
);
