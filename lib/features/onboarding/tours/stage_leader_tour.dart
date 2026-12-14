import 'package:flutter/material.dart';

import '../tour_step.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class StageLeaderTour {
  static const role = 'stage_leader';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'لوحة الخدمة', description: 'تعرف على الخدمة وملخصها العام.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'الحضور', description: 'افتح الاجتماعات لمتابعة تسجيل حضور الفصول ضمن نطاق عملك.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع أعداد التلاميذ وحالات الاعتماد.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'لوحة المرحلة', description: 'اختر المرحلة لعرض فصولها، ثم افتح فصلًا لمراجعة ملخصه وتلاميذه.'),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: 'المتابعة', description: 'تابع حالات التلاميذ وسجل الأنشطة وأولوية الغياب.'),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: 'التقارير والتحضير', description: 'من «المزيد» تصل إلى التقارير وتحضيري ومراجعة التحضيرات.'),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'لوحة الخدمة', description: 'تعرف على الخدمة وملخصها العام.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'الحضور', description: 'افتح الاجتماعات لمتابعة تسجيل حضور الفصول ضمن نطاق عملك.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع أعداد التلاميذ وحالات الاعتماد.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'لوحة المرحلة', description: 'اختر المرحلة لعرض فصولها، ثم افتح فصلًا لمراجعة تفاصيله.'),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: 'المتابعة', description: 'تابع الحالات وسجل الأنشطة وأولوية الغياب.'),
    TourStep(id: 'notebook', targetKey: ClassServantTourKeys.notebookShortcut, title: 'النوتة الروحية', description: 'راجع متابعة حياة التلاميذ من النوتة الروحية.'),
  ];
}
