import 'package:church_service_management_system/core/tour/tour.dart';

class ServantsTourIds {
  ServantsTourIds._();

  static const addServant = 'servants_add_button';
  static const filterButton = 'servants_filter_button';
  static const addButton = addServant;
  static const filterBar = filterButton;
  static const firstRow = 'servants_first_row';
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
      permissionPredicate: (role) =>
          role == 'super_admin' ||
          role == 'overall_leader' ||
          role == 'overall_helper',
    ),
    const TourStepDef(
      targetId: ServantsTourIds.filterButton,
      titleAr: 'تصفية الخدام',
      bodyAr: 'صفِّ قائمة الخدام حسب الدور أو المرحلة أو الفصل.',
    ),
    const TourStepDef(
      targetId: ServantsTourIds.firstRow,
      titleAr: 'بيانات الخادم',
      bodyAr: 'اعرض بيانات الخادم ودوره في الخدمة من هذه القائمة.',
    ),
  ],
);
