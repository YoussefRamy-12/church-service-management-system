import 'package:flutter/material.dart';

import '../tour_step.dart';

/// Stable keys attached only to the dashboard widgets highlighted by the tour.
abstract final class ClassServantTourKeys {
  static final assignedClass = GlobalKey(debugLabel: 'tour-assigned-class');
  static final attendance = GlobalKey(debugLabel: 'tour-attendance');
  static final studentsOverview = GlobalKey(debugLabel: 'tour-students-overview');
  static final studentsShortcut = GlobalKey(debugLabel: 'tour-students-shortcut');
  static final notebookShortcut = GlobalKey(debugLabel: 'tour-notebook-shortcut');
}

abstract final class ClassServantTour {
  static const role = 'class_servant';

  static List<TourStep> mobileSteps() => [
    TourStep(
      id: 'assigned-class',
      targetKey: ClassServantTourKeys.assignedClass,
      title: 'فصلك الدراسي',
      description: 'هنا ستجد المرحلة والفصل المرتبطين بحسابك. اضغط على البطاقة لفتح تفاصيل فصلك.',
    ),
    TourStep(
      id: 'attendance',
      targetKey: ClassServantTourKeys.attendance,
      title: 'تسجيل الحضور',
      description: 'ابدأ من هنا للوصول إلى الاجتماعات وتسجيل حضور تلاميذ فصلك.',
    ),
    TourStep(
      id: 'students-overview',
      targetKey: ClassServantTourKeys.studentsOverview,
      title: 'تلاميذ فصلك',
      description: 'راجع ملخص التلاميذ المسجلين في فصلك، ثم افتح قائمة التلاميذ لمزيد من التفاصيل.',
    ),
    TourStep(
      id: 'students-shortcut',
      targetKey: ClassServantTourKeys.studentsShortcut,
      title: 'قائمة التلاميذ',
      description: 'استخدم هذا الاختصار لفتح قائمة التلاميذ والبحث عن تلميذ.',
    ),
    TourStep(
      id: 'notebook-shortcut',
      targetKey: ClassServantTourKeys.notebookShortcut,
      title: 'النوتة الروحية',
      description: 'من هنا تنتقل إلى النوتة الروحية لمتابعة حياة التلاميذ.',
    ),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(
      id: 'assigned-class',
      targetKey: ClassServantTourKeys.assignedClass,
      title: 'فصلك الدراسي',
      description: 'هذه البطاقة تعرض المرحلة والفصل المرتبطين بحسابك، ومنها تفتح تفاصيل فصلك.',
    ),
    TourStep(
      id: 'students-overview',
      targetKey: ClassServantTourKeys.studentsOverview,
      title: 'تلاميذ فصلك',
      description: 'راجع ملخص التلاميذ المسجلين في فصلك من هذه المساحة.',
    ),
    TourStep(
      id: 'attendance',
      targetKey: ClassServantTourKeys.attendance,
      title: 'تسجيل الحضور',
      description: 'ابدأ تسجيل حضور الاجتماع من هذا الزر.',
    ),
    TourStep(
      id: 'students-shortcut',
      targetKey: ClassServantTourKeys.studentsShortcut,
      title: 'قائمة التلاميذ',
      description: 'افتح القائمة الكاملة للبحث ومراجعة بيانات التلاميذ.',
    ),
    TourStep(
      id: 'notebook-shortcut',
      targetKey: ClassServantTourKeys.notebookShortcut,
      title: 'النوتة الروحية',
      description: 'انتقل إلى النوتة الروحية لمتابعة التلاميذ.',
    ),
  ];
}
