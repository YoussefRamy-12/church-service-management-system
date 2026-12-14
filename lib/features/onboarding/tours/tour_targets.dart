import 'package:flutter/material.dart';

/// Dashboard and shell anchors shared by role-specific onboarding tours.
abstract final class ServiceDashboardTourKeys {
  static final serviceIdentity = GlobalKey(debugLabel: 'tour-service-identity');
  static final studentMetrics = GlobalKey(debugLabel: 'tour-student-metrics');
  static final quickActions = GlobalKey(debugLabel: 'tour-quick-actions');
  static final stagesOverview = GlobalKey(debugLabel: 'tour-stages-overview');
  static final reportsShortcut = GlobalKey(debugLabel: 'tour-reports-shortcut');
  static final servantsShortcut = GlobalKey(debugLabel: 'tour-servants-shortcut');
  static final followUpShortcut = GlobalKey(debugLabel: 'tour-follow-up-shortcut');
}

abstract final class ServiceShellTourKeys {
  static final moreMenu = GlobalKey(debugLabel: 'tour-more-menu');
  static final serviceSettings = GlobalKey(debugLabel: 'tour-service-settings');
  static final serviceBranding = GlobalKey(debugLabel: 'tour-service-branding');
}
