import 'package:church_service_management_system/core/tour/tour.dart';

class ReportsTourIds {
  ReportsTourIds._();

  static const tabs = 'reports_tabs';
  static const filterBar = 'reports_filter_bar';
  static const exportButton = 'reports_export_button';
  static const summaryCards = 'reports_summary_cards';
  static const studentDetailSummary = 'student_analytics_detail_summary';
}

final ScreenTour reportsTour = ScreenTour(
  screenId: 'reports',
  rolePredicate: (role) =>
      role == 'super_admin' ||
      role == 'overall_leader' ||
      role == 'overall_helper' ||
      role == 'stage_leader' ||
      role == 'class_leader',
  steps: [
    const TourStepDef(
      targetId: ReportsTourIds.tabs,
      titleAr: 'تبويبات التقارير',
      bodyAr: 'استعرض تقارير الحضور والمتابعة والنوتة الروحية والخدام.',
      expectedKind: TourTargetKind.tab,
    ),
    const TourStepDef(
      targetId: ReportsTourIds.filterBar,
      titleAr: 'تصفية الفترة والنطاق',
      bodyAr: 'اختر الفترة الزمنية أو المرحلة أو الفصل لتحديث الأرقام.',
      expectedKind: TourTargetKind.button,
    ),
    const TourStepDef(
      targetId: ReportsTourIds.summaryCards,
      titleAr: 'ملخص المؤشرات',
      bodyAr: 'تعرض هذه البطاقات نسب الحضور والمقارنات السريعة.',
      expectedKind: TourTargetKind.card,
    ),
    const TourStepDef(
      targetId: ReportsTourIds.exportButton,
      titleAr: 'تصدير التقرير',
      bodyAr: 'اضغط هنا لتصدير التقرير الحالي بصيغة مناسبة.',
      expectedKind: TourTargetKind.button,
    ),
  ],
);
