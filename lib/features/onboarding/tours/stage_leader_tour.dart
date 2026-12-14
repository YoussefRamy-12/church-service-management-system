import 'package:flutter/material.dart';

import '../tour_step.dart';
import '../../help/content/tour_copy.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class StageLeaderTour {
  static const role = 'stage_leader';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('stage_leader', 'service-identity').title, description: helpTourCopyFor('stage_leader', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('stage_leader', 'attendance').title, description: helpTourCopyFor('stage_leader', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('stage_leader', 'student-metrics').title, description: helpTourCopyFor('stage_leader', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('stage_leader', 'stages').title, description: helpTourCopyFor('stage_leader', 'stages').description),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: helpTourCopyFor('stage_leader', 'follow-up').title, description: helpTourCopyFor('stage_leader', 'follow-up').description),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: helpTourCopyFor('stage_leader', 'more-menu').title, description: helpTourCopyFor('stage_leader', 'more-menu').description),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('stage_leader', 'service-identity').title, description: helpTourCopyFor('stage_leader', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('stage_leader', 'attendance').title, description: helpTourCopyFor('stage_leader', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('stage_leader', 'student-metrics').title, description: helpTourCopyFor('stage_leader', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('stage_leader', 'stages').title, description: helpTourCopyFor('stage_leader', 'stages').description),
    TourStep(id: 'follow-up', targetKey: ServiceDashboardTourKeys.followUpShortcut, title: helpTourCopyFor('stage_leader', 'follow-up').title, description: helpTourCopyFor('stage_leader', 'follow-up').description),
    TourStep(id: 'notebook', targetKey: ClassServantTourKeys.notebookShortcut, title: helpTourCopyFor('stage_leader', 'notebook').title, description: helpTourCopyFor('stage_leader', 'notebook').description),
  ];
}
