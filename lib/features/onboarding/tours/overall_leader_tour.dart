import 'package:flutter/material.dart';

import '../tour_step.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class OverallLeaderTour {
  static const role = 'overall_leader';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'هوية الخدمة', description: 'راجع اسم الخدمة والكنيسة والشعار الظاهرين في لوحة البداية.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'متابعة الحضور', description: 'من هنا تصل إلى الاجتماعات وتراجع تسجيل حضور الفصول.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع إجمالي التلاميذ وحالات الاعتماد من ملخص الخدمة.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'المراحل والفصول', description: 'افتح المرحلة لمراجعة الفصول والتفاصيل التابعة لها.'),
    TourStep(id: 'quick-actions', targetKey: ServiceDashboardTourKeys.quickActions, title: 'الوصول السريع', description: 'اختصارات للوصول إلى التلاميذ والمتابعة والتقارير وإدارة الخدام.'),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: 'إعدادات الخدمة وبياناتها', description: 'افتح «المزيد» للوصول إلى إعدادات الخدمة وبياناتها وشعارها.'),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: 'هوية الخدمة', description: 'هذه بطاقة تعريف الخدمة والكنيسة.'),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: 'متابعة الحضور', description: 'افتح الاجتماعات لمتابعة حضور الفصول.'),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: 'مؤشرات التلاميذ', description: 'تابع أعداد التلاميذ وحالات الاعتماد.'),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: 'المراحل والفصول', description: 'انتقل إلى المرحلة ثم افتح لوحة الفصل.'),
    TourStep(id: 'reports', targetKey: ServiceDashboardTourKeys.reportsShortcut, title: 'التقارير', description: 'راجع مؤشرات الحضور والتلاميذ والمتابعة.'),
    TourStep(id: 'servants', targetKey: ServiceDashboardTourKeys.servantsShortcut, title: 'إدارة الخدام', description: 'تابع فريق الخدمة وصلاحياته من هذه الصفحة.'),
    TourStep(id: 'service-settings', targetKey: ServiceShellTourKeys.serviceSettings, title: 'إعدادات الخدمة', description: 'من القائمة الجانبية افتح إعدادات الخدمة ومواعيد الاجتماعات.'),
    TourStep(id: 'service-branding', targetKey: ServiceShellTourKeys.serviceBranding, title: 'بيانات الخدمة', description: 'حدّث الاسم والشعار والألوان والهوية البصرية للخدمة.'),
  ];
}
