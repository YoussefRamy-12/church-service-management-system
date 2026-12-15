import 'package:church_service_management_system/core/tour/tour.dart';

class ServantsTourIds {
  ServantsTourIds._();

  static const addServant = 'servants_add_button';
  static const filterButton = 'servants_filter_button';
  static const addButton = addServant;
  static const filterBar = filterButton;
  static const firstRow = 'servants_first_row';
  static const refreshButton = 'servants_refresh_button';
}

final ScreenTour servantsTour = ScreenTour(
  screenId: 'servants',
  rolePredicate: (role) =>
      role == 'super_admin' ||
      role == 'overall_leader' ||
      role == 'overall_helper' ||
      role == 'class_leader',
  steps: [
    const TourStepDef(
      targetId: ServantsTourIds.addServant,
      titleAr: 'إضافة خادم',
      bodyAr: 'اضغط هنا لإضافة خادم جديد وتحديد دوره في الخدمة.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'إضافة خادم',
    ),
    const TourStepDef(
      targetId: ServantsTourIds.filterButton,
      titleAr: 'تصفية الخدام',
      bodyAr: 'صفِّ قائمة الخدام حسب الدور أو المرحلة أو الفصل.',
      expectedKind: TourTargetKind.field,
    ),
    const TourStepDef(
      targetId: ServantsTourIds.firstRow,
      titleAr: 'بيانات الخادم',
      bodyAr: 'اعرض بيانات الخادم ودوره في الخدمة من هذه القائمة.',
    ),
    const TourStepDef(
      targetId: ServantsTourIds.refreshButton,
      titleAr: 'تحديث القائمة',
      bodyAr: 'اضغط هنا لتحديث قائمة الخدام ومزامنة البيانات.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث',
    ),
  ],
);

/// Returns the Servants tour with its management step gated by the real page
/// permission for the active role.
ScreenTour servantsTourForRole(String role) {
  final canAssign = role == 'super_admin' ||
      role == 'overall_leader' ||
      role == 'overall_helper';
  final addStep = servantsTour.steps.first;
  return ScreenTour(
    screenId: servantsTour.screenId,
    rolePredicate: servantsTour.rolePredicate,
    steps: [
      TourStepDef(
        targetId: addStep.targetId,
        titleAr: addStep.titleAr,
        bodyAr: addStep.bodyAr,
        shape: addStep.shape,
        align: addStep.align,
        beforeStep: addStep.beforeStep,
        permissionPredicate: () => canAssign,
      ),
      ...servantsTour.steps.skip(1),
    ],
  );
}
