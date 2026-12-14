import 'package:flutter/material.dart';

import '../tour_step.dart';
import '../../help/content/tour_copy.dart';
import 'tour_targets.dart';
import 'class_servant_tour.dart';

abstract final class OverallHelperTour {
  static const role = 'overall_helper';

  static List<TourStep> mobileSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('overall_helper', 'service-identity').title, description: helpTourCopyFor('overall_helper', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('overall_helper', 'attendance').title, description: helpTourCopyFor('overall_helper', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('overall_helper', 'student-metrics').title, description: helpTourCopyFor('overall_helper', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('overall_helper', 'stages').title, description: helpTourCopyFor('overall_helper', 'stages').description),
    TourStep(id: 'quick-actions', targetKey: ServiceDashboardTourKeys.quickActions, title: helpTourCopyFor('overall_helper', 'quick-actions').title, description: helpTourCopyFor('overall_helper', 'quick-actions').description),
    TourStep(id: 'more-menu', targetKey: ServiceShellTourKeys.moreMenu, title: helpTourCopyFor('overall_helper', 'more-menu').title, description: helpTourCopyFor('overall_helper', 'more-menu').description),
  ];

  static List<TourStep> desktopSteps() => [
    TourStep(id: 'service-identity', targetKey: ServiceDashboardTourKeys.serviceIdentity, title: helpTourCopyFor('overall_helper', 'service-identity').title, description: helpTourCopyFor('overall_helper', 'service-identity').description),
    TourStep(id: 'attendance', targetKey: ClassServantTourKeys.attendance, title: helpTourCopyFor('overall_helper', 'attendance').title, description: helpTourCopyFor('overall_helper', 'attendance').description),
    TourStep(id: 'student-metrics', targetKey: ServiceDashboardTourKeys.studentMetrics, title: helpTourCopyFor('overall_helper', 'student-metrics').title, description: helpTourCopyFor('overall_helper', 'student-metrics').description),
    TourStep(id: 'stages', targetKey: ServiceDashboardTourKeys.stagesOverview, title: helpTourCopyFor('overall_helper', 'stages').title, description: helpTourCopyFor('overall_helper', 'stages').description),
    TourStep(id: 'reports', targetKey: ServiceDashboardTourKeys.reportsShortcut, title: helpTourCopyFor('overall_helper', 'reports').title, description: helpTourCopyFor('overall_helper', 'reports').description),
    TourStep(id: 'servants', targetKey: ServiceDashboardTourKeys.servantsShortcut, title: helpTourCopyFor('overall_helper', 'servants').title, description: helpTourCopyFor('overall_helper', 'servants').description),
    TourStep(id: 'service-branding', targetKey: ServiceShellTourKeys.serviceBranding, title: helpTourCopyFor('overall_helper', 'service-branding').title, description: helpTourCopyFor('overall_helper', 'service-branding').description),
  ];
}
