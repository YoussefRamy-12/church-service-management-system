import 'package:church_service_management_system/core/tour/tour.dart';

class WeeklyPrepTourIds {
  WeeklyPrepTourIds._();

  static const viewSwitcher = 'weekly_prep_view_switcher';
  static const lessonCard = 'weekly_prep_lesson_card';
  static const checklist = 'weekly_prep_checklist';
  static const leadershipReview = 'weekly_prep_leadership_review';
  static const refreshButton = 'weekly_prep_refresh_button';
}

const _weeklyPrepLeaderRoles = <String>{
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'super_admin',
};

final ScreenTour weeklyPrepTour = ScreenTour(
  screenId: 'weekly_prep',
  rolePredicate: (role) => true,
  steps: [
    const TourStepDef(
      targetId: WeeklyPrepTourIds.viewSwitcher,
      titleAr: 'التبديل بين العرضين',
      bodyAr: 'بدّل بين عرض الخادم وعرض القيادة لمتابعة التحضير.',
      expectedKind: TourTargetKind.button,
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.lessonCard,
      titleAr: 'الدرس الأسبوعي',
      bodyAr: 'يعرض عنوان الدرس والملفات المرفقة للأسبوع الحالي.',
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.checklist,
      titleAr: 'إرسال التحضير',
      bodyAr: 'بعد الانتهاء من قراءة الدرس، اضغط هنا لإرسال التحضير للمراجعة.',
      expectedKind: TourTargetKind.button,
    ),
    const TourStepDef(
      targetId: WeeklyPrepTourIds.leadershipReview,
      titleAr: 'مراجعة التحضير',
      bodyAr: 'يعرض ملخص حالات تحضير الخدام للمتابعة والاعتماد.',
    ),
  ],
);

/// Role-aware tour for [WeeklyPrepPage] matching the active default view.
ScreenTour weeklyPrepTourForRole(String role) {
  final isLeader = _weeklyPrepLeaderRoles.contains(role);
  if (isLeader) {
    return ScreenTour(
      screenId: weeklyPrepTour.screenId,
      rolePredicate: weeklyPrepTour.rolePredicate,
      steps: const [
        TourStepDef(
          targetId: WeeklyPrepTourIds.viewSwitcher,
          titleAr: 'التبديل بين العرضين',
          bodyAr: 'بدّل بين عرض الخادم وعرض القيادة لمتابعة التحضير.',
          expectedKind: TourTargetKind.button,
        ),
        TourStepDef(
          targetId: WeeklyPrepTourIds.leadershipReview,
          titleAr: 'ملخص التحضير',
          bodyAr: 'يعرض إحصائيات الخدام وبانتظار المراجعة والمعتمدين.',
        ),
        TourStepDef(
          targetId: WeeklyPrepTourIds.refreshButton,
          titleAr: 'تحديث القائمة',
          bodyAr: 'اضغط هنا لتحديث ملفات الدروس وحالات التحضير.',
          expectedKind: TourTargetKind.icon,
          expectedLabel: 'تحديث',
        ),
      ],
    );
  }
  return ScreenTour(
    screenId: weeklyPrepTour.screenId,
    rolePredicate: weeklyPrepTour.rolePredicate,
    steps: const [
      TourStepDef(
        targetId: WeeklyPrepTourIds.lessonCard,
        titleAr: 'الدرس الأسبوعي',
        bodyAr: 'يعرض عنوان الدرس والمرحلة والأسبوع الحالي.',
      ),
      TourStepDef(
        targetId: WeeklyPrepTourIds.checklist,
        titleAr: 'إرسال التحضير',
        bodyAr:
            'بعد الانتهاء من قراءة الدرس، اضغط هنا لإرسال التحضير للمراجعة.',
        expectedKind: TourTargetKind.button,
      ),
      TourStepDef(
        targetId: WeeklyPrepTourIds.refreshButton,
        titleAr: 'تحديث الدرس',
        bodyAr: 'اضغط هنا لتحديث حالة التحضير وملف الدرس.',
        expectedKind: TourTargetKind.icon,
        expectedLabel: 'تحديث',
      ),
    ],
  );
}
