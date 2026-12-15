import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across the spiritual notebook feature.
abstract final class NotebookTourIds {
  // SpiritualNotebookPage
  static const rosterTab = 'notebook-roster-tab';
  static const leaderboardTab = 'notebook-leaderboard-tab';
  static const settingsTab = 'notebook-settings-tab';
  static const firstStudentRow = 'notebook-first-student-row';
  static const leaderboardInnerTabs = 'notebook-leaderboard-inner-tabs';

  // SpiritualNotebookStudentPage + confirm sheet
  static const studentPointsSummary = 'notebook-student-points-summary';
  static const studentBonusSection = 'notebook-student-bonus-section';
  static const studentSaveAction = 'notebook-student-save-action';
}

const _configureAllowedRoles = <String>{
  'overall_leader',
  'overall_helper',
  'super_admin',
};

/// Guided tour for [SpiritualNotebookPage] (roster, leaderboard, and
/// role-gated settings tab).
final spiritualNotebookTour = const ScreenTour(
  screenId: 'spiritual_notebook',
  steps: const [
    TourStepDef(
      targetId: NotebookTourIds.rosterTab,
      titleAr: 'تبويب الدفاتر',
      bodyAr: 'يعرض قائمة التلاميذ لتسجيل أنشطتهم الأسبوعية في الدفتر الروحي.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.firstStudentRow,
      titleAr: 'اختيار تلميذ',
      bodyAr: 'اضغط على أي تلميذ لفتح دفتره الروحي وتسجيل نقاط الأسبوع.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.leaderboardTab,
      titleAr: 'لوحة الشرف',
      bodyAr: 'انتقل إلى لوحة الشرف لمتابعة ترتيب التلاميذ ونقاطهم.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.leaderboardInnerTabs,
      titleAr: 'ترتيب الأسبوع والترتيب العام',
      bodyAr: 'بدّل بين شرف الأسبوع الحالي والترتيب العام على مستوى الفصل أو الخدمة.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.settingsTab,
      titleAr: 'إعدادات الدفتر',
      bodyAr: 'تحكّم في الأنشطة، النقاط، وصلاحيات النقاط التشجيعية.',
    ),
  ],
);

/// Role-gated tour for [SpiritualNotebookPage] settings tab (`canConfigure`).
final spiritualNotebookSettingsTour = const ScreenTour(
  screenId: 'spiritual_notebook_settings',
  rolePredicate: _configureAllowedRoles.contains,
  steps: const [
    TourStepDef(
      targetId: NotebookTourIds.settingsTab,
      titleAr: 'إعدادات الدفتر',
      bodyAr: 'يمكنك من هنا إدارة الأنشطة والنقاط التشجيعية للدفتر الروحي.',
    ),
  ],
);

/// Guided tour for [SpiritualNotebookStudentPage] and its confirmation action.
final spiritualNotebookStudentTour = const ScreenTour(
  screenId: 'spiritual_notebook_student',
  steps: const [
    TourStepDef(
      targetId: NotebookTourIds.studentPointsSummary,
      titleAr: 'ملخص النقاط',
      bodyAr: 'يعرض إجمالي نقاط الأسبوع المحسوبة من الأنشطة المختارة.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.studentBonusSection,
      titleAr: 'النقاط التشجيعية',
      bodyAr: 'أضف نقاطاً تشجيعية إضافية مع ذكر السبب عند السماح بذلك.',
    ),
    TourStepDef(
      targetId: NotebookTourIds.studentSaveAction,
      titleAr: 'حفظ وتأكيد التسجيل',
      bodyAr: 'اضغط هنا لمراجعة الملخص وتأكيد حفظ نقاط التلميذ.',
    ),
  ],
);
