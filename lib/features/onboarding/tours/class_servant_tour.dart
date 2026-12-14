import 'package:flutter/material.dart';

import '../tour_step.dart';
import '../../help/content/tour_copy.dart';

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
      title: helpTourCopyFor('class_servant', 'assigned-class').title,
      description: helpTourCopyFor('class_servant', 'assigned-class').description,
    ),
    TourStep(
      id: 'attendance',
      targetKey: ClassServantTourKeys.attendance,
      title: helpTourCopyFor('class_servant', 'attendance').title,
      description: helpTourCopyFor('class_servant', 'attendance').description,
    ),
    TourStep(
      id: 'students-overview',
      targetKey: ClassServantTourKeys.studentsOverview,
      title: helpTourCopyFor('class_servant', 'students-overview').title,
      description: helpTourCopyFor('class_servant', 'students-overview').description,
    ),
    TourStep(
      id: 'students-shortcut',
      targetKey: ClassServantTourKeys.studentsShortcut,
      title: helpTourCopyFor('class_servant', 'students-shortcut').title,
      description: helpTourCopyFor('class_servant', 'students-shortcut').description,
    ),
    TourStep(
      id: 'notebook-shortcut',
      targetKey: ClassServantTourKeys.notebookShortcut,
      title: helpTourCopyFor('class_servant', 'notebook-shortcut').title,
      description: helpTourCopyFor('class_servant', 'notebook-shortcut').description,
    ),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(
      id: 'assigned-class',
      targetKey: ClassServantTourKeys.assignedClass,
      title: helpTourCopyFor('class_servant', 'assigned-class').title,
      description: helpTourCopyFor('class_servant', 'assigned-class').description,
    ),
    TourStep(
      id: 'students-overview',
      targetKey: ClassServantTourKeys.studentsOverview,
      title: helpTourCopyFor('class_servant', 'students-overview').title,
      description: helpTourCopyFor('class_servant', 'students-overview').description,
    ),
    TourStep(
      id: 'attendance',
      targetKey: ClassServantTourKeys.attendance,
      title: helpTourCopyFor('class_servant', 'attendance').title,
      description: helpTourCopyFor('class_servant', 'attendance').description,
    ),
    TourStep(
      id: 'students-shortcut',
      targetKey: ClassServantTourKeys.studentsShortcut,
      title: helpTourCopyFor('class_servant', 'students-shortcut').title,
      description: helpTourCopyFor('class_servant', 'students-shortcut').description,
    ),
    TourStep(
      id: 'notebook-shortcut',
      targetKey: ClassServantTourKeys.notebookShortcut,
      title: helpTourCopyFor('class_servant', 'notebook-shortcut').title,
      description: helpTourCopyFor('class_servant', 'notebook-shortcut').description,
    ),
  ];
}
