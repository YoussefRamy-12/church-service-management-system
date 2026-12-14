import '../tour_step.dart';
import '../../help/content/tour_copy.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class ClassLeaderTour {
  static const role = 'class_leader';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor(role, 'service-identity').title, description: helpTourCopyFor(role, 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor(role, 'attendance').title, description: helpTourCopyFor(role, 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor(role, 'student-metrics').title, description: helpTourCopyFor(role, 'student-metrics').description),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: helpTourCopyFor(role, 'follow-up').title, description: helpTourCopyFor(role, 'follow-up').description),
    TourStep(id: 'notebook', targetKey: ClassServantTourKeys.notebookShortcut, title: helpTourCopyFor(role, 'notebook').title, description: helpTourCopyFor(role, 'notebook').description),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: helpTourCopyFor(role, 'more-menu').title, description: helpTourCopyFor(role, 'more-menu').description),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor(role, 'service-identity').title, description: helpTourCopyFor(role, 'service-identity').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor(role, 'student-metrics').title, description: helpTourCopyFor(role, 'student-metrics').description),
    TourStep(id: 'assigned-class', targetKey: ClassServantTourKeys.assignedClass, title: helpTourCopyFor(role, 'assigned-class').title, description: helpTourCopyFor(role, 'assigned-class').description),
    TourStep(id: 'students-overview', targetKey: ClassServantTourKeys.studentsOverview, title: helpTourCopyFor(role, 'students-overview').title, description: helpTourCopyFor(role, 'students-overview').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor(role, 'attendance').title, description: helpTourCopyFor(role, 'attendance').description),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: helpTourCopyFor(role, 'follow-up').title, description: helpTourCopyFor(role, 'follow-up').description),
    TourStep(id: 'notebook', targetKey: ClassServantTourKeys.notebookShortcut, title: helpTourCopyFor(role, 'notebook').title, description: helpTourCopyFor(role, 'notebook').description),
    TourStep(id: 'quick-actions', targetKey: ServiceDashboardTourKeys.quickActions, title: helpTourCopyFor(role, 'quick-actions').title, description: helpTourCopyFor(role, 'quick-actions').description),
  ];
}
