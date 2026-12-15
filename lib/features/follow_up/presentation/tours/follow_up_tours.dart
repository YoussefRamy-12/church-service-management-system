import 'package:church_service_management_system/core/tour/tour.dart';

class FollowUpTourIds {
  FollowUpTourIds._();

  static const hubTabs = 'follow_up_hub_tabs';
  static const hubFilter = 'follow_up_hub_filter';
  static const hubFirstCard = 'follow_up_hub_first_card';

  static const createStudent = 'follow_up_create_student';
  static const createPriority = 'follow_up_create_priority';
  static const createAssignServants = 'follow_up_create_assign_servants';
  static const createSubmit = 'follow_up_create_submit';

  static const detailsStatus = 'follow_up_details_status';
  static const detailsServants = 'follow_up_details_servants';
  static const detailsTimeline = 'follow_up_details_timeline';
}

final ScreenTour followUpHubTour = ScreenTour(
  screenId: 'follow_up_hub',
  rolePredicate: (role) => true,
  steps: [
    const TourStepDef(
      targetId: FollowUpTourIds.hubTabs,
      titleAr: 'أقسام المتابعة',
      bodyAr: 'تنقّل بين المتابعة المفتوحة والمتابعة الأسبوعية وأولويات الغياب.',
      expectedKind: TourTargetKind.tab,
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.hubFilter,
      titleAr: 'البحث والتصفية',
      bodyAr: 'ابحث عن تلميذ أو صفِّ الحالات حسب الأولوية والحالة.',
      expectedKind: TourTargetKind.field,
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.hubFirstCard,
      titleAr: 'بطاقة الحالة',
      bodyAr: 'تظهر هنا حالات المتابعة؛ اضغط على أي بطاقة لعرض التفاصيل أو تسجيل تواصل جديد.',
    ),
  ],
);

final ScreenTour createFollowUpCaseTour = ScreenTour(
  screenId: 'follow_up_create',
  rolePredicate: (role) => true,
  steps: [
    const TourStepDef(
      targetId: FollowUpTourIds.createStudent,
      titleAr: 'اختيار التلميذ',
      bodyAr: 'اختر التلميذ الذي تريد فتح حالة متابعة له.',
      expectedKind: TourTargetKind.field,
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.createPriority,
      titleAr: 'الأولوية والسبب',
      bodyAr: 'حدد درجة الأولوية واكتب سبب المتابعة بوضوح.',
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.createAssignServants,
      titleAr: 'تعيين الخدام',
      bodyAr: 'اختر الخدام المسؤولين عن متابعة هذه الحالة.',
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.createSubmit,
      titleAr: 'حفظ الحالة',
      bodyAr: 'اضغط هنا لحفظ حالة المتابعة وبدء العمل عليها.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'إنشاء حالة المتابعة',
    ),
  ],
);

/// Role-aware tour for [CreateFollowUpCasePage].
///
/// Only leadership roles can assign servants to a new follow-up case.
ScreenTour createFollowUpCaseTourForRole(String role) {
  final isLeader =
      role == 'overall_leader' ||
      role == 'overall_helper' ||
      role == 'stage_leader' ||
      role == 'class_leader' ||
      role == 'super_admin';
  if (isLeader) return createFollowUpCaseTour;
  return ScreenTour(
    screenId: createFollowUpCaseTour.screenId,
    rolePredicate: createFollowUpCaseTour.rolePredicate,
    steps: createFollowUpCaseTour.steps
        .where((s) => s.targetId != FollowUpTourIds.createAssignServants)
        .toList(),
  );
}

final ScreenTour followUpCaseDetailsTour = ScreenTour(
  screenId: 'follow_up_details',
  rolePredicate: (role) => true,
  steps: [
    const TourStepDef(
      targetId: FollowUpTourIds.detailsStatus,
      titleAr: 'حالة المتابعة',
      bodyAr: 'تابع حالة القضية الحالية أو حدّثها وفق صلاحيتك.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'تغيير الحالة',
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.detailsServants,
      titleAr: 'الخدام المعيّنون',
      bodyAr: 'راجع الخدام المعيّنين للحالة أو أضف خادماً جديداً.',
    ),
    const TourStepDef(
      targetId: FollowUpTourIds.detailsTimeline,
      titleAr: 'سجل الأنشطة',
      bodyAr: 'يعرض هذا القسم كل الزيارات والمكالمات المسجلة للحالة.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'تسجيل متابعة',
    ),
  ],
);
