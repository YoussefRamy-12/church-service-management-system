import 'package:flutter/material.dart';

import '../tour_step.dart';
import '../../help/content/tour_copy.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class OverallLeaderTour {
  static const role = 'overall_leader';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('overall_leader', 'service-identity').title, description: helpTourCopyFor('overall_leader', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('overall_leader', 'attendance').title, description: helpTourCopyFor('overall_leader', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('overall_leader', 'student-metrics').title, description: helpTourCopyFor('overall_leader', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('overall_leader', 'stages').title, description: helpTourCopyFor('overall_leader', 'stages').description),
    TourStep(id: 'quick-actions', targetKey: ServiceDashboardTourKeys.quickActions, title: helpTourCopyFor('overall_leader', 'quick-actions').title, description: helpTourCopyFor('overall_leader', 'quick-actions').description),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: helpTourCopyFor('overall_leader', 'more-menu').title, description: helpTourCopyFor('overall_leader', 'more-menu').description),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('overall_leader', 'service-identity').title, description: helpTourCopyFor('overall_leader', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('overall_leader', 'attendance').title, description: helpTourCopyFor('overall_leader', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('overall_leader', 'student-metrics').title, description: helpTourCopyFor('overall_leader', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('overall_leader', 'stages').title, description: helpTourCopyFor('overall_leader', 'stages').description),
    TourStep(id: 'reports', targetKey: ServiceDashboardTourKeys.reportsShortcut, title: helpTourCopyFor('overall_leader', 'reports').title, description: helpTourCopyFor('overall_leader', 'reports').description),
    TourStep(id: 'servants', targetKey: ServiceDashboardTourKeys.servantsShortcut, title: helpTourCopyFor('overall_leader', 'servants').title, description: helpTourCopyFor('overall_leader', 'servants').description),
    TourStep(id: 'service-settings', targetKey: ServiceShellTourKeys.serviceSettings, title: helpTourCopyFor('overall_leader', 'service-settings').title, description: helpTourCopyFor('overall_leader', 'service-settings').description),
    TourStep(id: 'service-branding', targetKey: ServiceShellTourKeys.serviceBranding, title: helpTourCopyFor('overall_leader', 'service-branding').title, description: helpTourCopyFor('overall_leader', 'service-branding').description),
  ];
}
