import 'package:church_service_management_system/core/tour/tour.dart';

class ExportTourIds {
  ExportTourIds._();

  static const scopeSelector = 'export_scope_selector';
  static const options = 'export_options';
  static const actionButton = 'export_action_button';
}

bool _canAccessExportTour(String role) =>
    role == 'super_admin' || role == 'overall_leader' || role == 'overall_helper';

final ScreenTour exportTour = const ScreenTour(
  screenId: 'export',
  rolePredicate: _canAccessExportTour,
  steps: const [
    TourStepDef(
      targetId: ExportTourIds.scopeSelector,
      titleAr: 'نطاق التصدير',
      bodyAr: 'اختر تصدير بيانات الخدمة بالكامل أو مرحلة أو فصل محدد.',
    ),
    TourStepDef(
      targetId: ExportTourIds.options,
      titleAr: 'خيارات الملف',
      bodyAr: 'حدد البيانات المطلوب تضمينها في ملف التصدير.',
    ),
    TourStepDef(
      targetId: ExportTourIds.actionButton,
      titleAr: 'بدء التصدير',
      bodyAr: 'اضغط هنا لإنشاء الملف وتنزيله على جهازك.',
    ),
  ],
);

final ScreenTour graduationTour = const ScreenTour(
  screenId: 'graduation',
  rolePredicate: _canAccessExportTour,
  steps: const [
    TourStepDef(
      targetId: ExportTourIds.scopeSelector,
      titleAr: 'نطاق التخرج',
      bodyAr: 'اختر المرحلة أو الفصل المراد تجهيز بيانات تخرجه.',
    ),
    TourStepDef(
      targetId: ExportTourIds.actionButton,
      titleAr: 'تنفيذ التصدير',
      bodyAr: 'اضغط هنا لتصدير كشف التخرج النهائي.',
    ),
  ],
);
