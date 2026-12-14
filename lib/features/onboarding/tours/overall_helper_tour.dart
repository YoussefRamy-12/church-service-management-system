import 'package:flutter/material.dart';

import '../tour_step.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class OverallHelperTour {
  static const role = 'overall_helper';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'هوية الخدمة', description: 'تعرف على الخدمة والكنيسة التي تعمل ضمنها.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'متابعة الحضور', description: 'من هنا تصل إلى الاجتماعات وتسجيل حضور الفصول.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع إجمالي التلاميذ وحالات الاعتماد.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'المراحل والفصول', description: 'افتح المرحلة لمراجعة الفصول والتلاميذ التابعين لها.'),
    TourStep(id: 'quick-actions', targetKey: ServiceDashboardTourKeys.quickActions, title: 'الوصول السريع', description: 'اختصارات التلاميذ والمتابعة والتقارير وإدارة الخدام.'),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: 'بيانات الخدمة', description: 'من «المزيد» افتح بيانات الخدمة لتعديل الشعار والألوان إذا كانت صلاحيات حسابك تسمح.'),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'هوية الخدمة', description: 'هذه بطاقة تعريف الخدمة والكنيسة.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'متابعة الحضور', description: 'افتح الاجتماعات لمتابعة تسجيل حضور الفصول.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع أعداد التلاميذ وحالات الاعتماد.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'المراحل والفصول', description: 'انتقل إلى المرحلة ثم افتح لوحة الفصل.'),
    TourStep(id: 'reports', targetKey: ServiceDashboardTourKeys.reportsShortcut, title: 'التقارير', description: 'راجع مؤشرات الخدمة من التقارير والإحصائيات.'),
    TourStep(id: 'servants', targetKey: ServiceDashboardTourKeys.servantsShortcut, title: 'إدارة الخدام', description: 'تابع فريق الخدمة وإدارة الخدام.'),
    TourStep(id: 'service-branding', targetKey: ServiceShellTourKeys.serviceBranding, title: 'بيانات الخدمة', description: 'حدّث الشعار والألوان والهوية البصرية إذا كانت الصلاحية متاحة لحسابك.'),
  ];
}
