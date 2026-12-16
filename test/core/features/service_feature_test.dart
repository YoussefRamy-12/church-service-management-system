import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_feature_tour_filter.dart';
import 'package:church_service_management_system/core/tour/tour_models.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/export/export_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';
import 'package:church_service_management_system/features/weekly_prep/weekly_prep_module.dart';

void main() {
  const registry = ServiceFeatureRegistry([
    attendanceFeature,
    followUpFeature,
    reportsFeature,
    weeklyPrepFeature,
    spiritualNotebookFeature,
    exportFeature,
    graduationFeature,
    pointsStoreFeature,
    pointsPosFeature,
    seasonResetFeature,
  ]);

  test('route, navigation, dashboard, help and tour IDs resolve to modules', () {
    expect(registry.featureForRoute('attendance/session/meeting'), 'attendance');
    expect(registry.featureForRoute('settings/meetings'), 'attendance');
    expect(registry.featureForRoute('points-store/pos'), 'pos');
    expect(registry.featureForRoute('points-store/season-reset'), 'season_reset');
    expect(
      registry.featureForRoute('settings/points-store/operators'),
      'points_store',
    );
    expect(registry.featureForNavSegment('follow-up'), 'follow_up');
    expect(
      registry.featureForDashboardShortcut('dashboard_reports'),
      'reports',
    );
    expect(registry.featureForHelpFeature('meeting_management'), 'attendance');
    expect(
      registry.featureForTourTarget('reports_tabs'),
      'reports',
    );
    expect(
      registry.featureForTourTarget('student_tab_follow_up'),
      'follow_up',
    );
    expect(registry.featureForTourScreen('graduation'), 'graduation');
    expect(registry.featureForRoute('students'), isNull);
  });

  test('dependency groups use OR within each group and AND between groups', () {
    final values = <String, bool>{
      'attendance': false,
      'reports': true,
      'spiritual_notebook': false,
      'bonus_points': true,
      'points_store': true,
      'pos': true,
      'season_reset': true,
    };
    final snapshot = ServiceFeatureSnapshot(values: values);

    expect(snapshot.isEnabled('reports', registry), isFalse);
    expect(snapshot.isEnabled('points_store', registry), isTrue);
    expect(snapshot.isEnabled('pos', registry), isTrue);
    expect(snapshot.isEnabled('season_reset', registry), isTrue);

    final invalid = <String, bool>{
      ...values,
      'bonus_points': false,
      'points_store': true,
      'pos': true,
      'season_reset': true,
    };
    expect(
      registry.dependencyErrors(invalid),
      containsAll(['points_store', 'pos', 'season_reset']),
    );
  });

  test('a loaded snapshot treats missing registered feature rows as disabled', () {
    final snapshot = ServiceFeatureSnapshot.withFallbacks(
      values: const {'attendance': true, 'reports': true},
      registry: registry,
    );

    expect(snapshot.isEnabled('attendance', registry), isTrue);
    expect(snapshot.isEnabled('reports', registry), isTrue);
    expect(snapshot.isEnabled('follow_up', registry), isFalse);
    expect(snapshot.isEnabled('weekly_prep', registry), isFalse);
    expect(snapshot.isEnabled('spiritual_notebook', registry), isFalse);
    expect(snapshot.isEnabled('export', registry), isFalse);
    expect(snapshot.isEnabled('graduation', registry), isFalse);
    expect(snapshot.isEnabled('points_store', registry), isFalse);
    expect(snapshot.isEnabled('pos', registry), isFalse);
    expect(snapshot.isEnabled('season_reset', registry), isFalse);
  });

  test('offline defaults fail open for ordinary modules and closed for online-only modules', () {
    final snapshot = ServiceFeatureSnapshot.offlineDefaults(registry);

    expect(snapshot.isEnabled('attendance', registry), isTrue);
    expect(snapshot.isEnabled('follow_up', registry), isTrue);
    expect(snapshot.isEnabled('spiritual_notebook', registry), isTrue);
    expect(snapshot.isEnabled('reports', registry), isTrue);
    expect(snapshot.isEnabled('points_store', registry), isFalse);
    expect(snapshot.isEnabled('pos', registry), isFalse);
    expect(snapshot.isEnabled('season_reset', registry), isFalse);
  });

  test('central route guard redirects disabled deep links to the service dashboard', () {
    final flags = ServiceFeatureSnapshot(values: {
      'attendance': true,
      'follow_up': false,
      'reports': false,
      'weekly_prep': true,
      'spiritual_notebook': true,
      'export': true,
      'graduation': true,
      'points_store': false,
      'pos': false,
      'season_reset': false,
    });

    expect(
      serviceFeatureRedirectForPath(
        '/service/service-1/follow-up/case-1',
        registry,
        flags,
      ),
      '/service/service-1/dashboard?moduleDisabled=follow_up',
    );
    expect(
      serviceFeatureRedirectForPath(
        '/service/service-1/students',
        registry,
        flags,
      ),
      isNull,
    );
    expect(
      serviceFeatureRedirectForPath(
        '/service/service-1/points-store/pos',
        registry,
        flags,
      ),
      '/service/service-1/dashboard?moduleDisabled=pos',
    );
    expect(
      serviceFeatureDashboardRedirect(
        'service-1',
        'attendance',
        registry,
        flags,
      ),
      isNull,
    );
    final attendanceDisabled = ServiceFeatureSnapshot(values: {
      ...flags.values,
      'attendance': false,
    });
    expect(
      serviceFeatureDashboardRedirect(
        'service-1',
        'attendance',
        registry,
        attendanceDisabled,
      ),
      '/service/service-1/dashboard?moduleDisabled=attendance',
    );
  });

  test('student details tour omits the follow-up step when its module is disabled', () {
    final flags = ServiceFeatureSnapshot(values: {
      'attendance': true,
      'follow_up': false,
      'reports': true,
      'weekly_prep': true,
      'spiritual_notebook': true,
      'export': true,
      'graduation': true,
      'points_store': false,
      'pos': false,
      'season_reset': false,
    });
    const tour = ScreenTour(
      screenId: 'student_details',
      steps: [
        TourStepDef(
          targetId: 'student_details_header',
          titleAr: 'ملف التلميذ',
          bodyAr: '...',
        ),
        TourStepDef(
          targetId: 'student_tab_follow_up',
          titleAr: 'سجل الافتقاد',
          bodyAr: '...',
        ),
      ],
    );

    final filtered = filterServiceFeatureTour(tour, flags, registry);
    expect(filtered, isNotNull);
    expect(filtered!.steps.map((step) => step.targetId), [
      'student_details_header',
    ]);
  });

  test('tour filtering removes disabled feature screens and target steps', () {
    final flags = ServiceFeatureSnapshot(values: {
      'attendance': true,
      'follow_up': true,
      'reports': false,
      'weekly_prep': true,
      'spiritual_notebook': false,
      'export': true,
      'graduation': false,
      'points_store': false,
      'pos': false,
      'season_reset': false,
    });

    const reportsTour = ScreenTour(
      screenId: 'reports',
      steps: [TourStepDef(targetId: 'reports_tabs', titleAr: 'التقارير', bodyAr: '...')],
    );
    expect(
      filterServiceFeatureTour(reportsTour, flags, registry),
      isNull,
    );

    const dashboardTour = ScreenTour(
      screenId: 'dashboard',
      steps: [
        TourStepDef(
          targetId: 'dashboard-reports-shortcut',
          titleAr: 'التقارير',
          bodyAr: '...',
        ),
        TourStepDef(
          targetId: 'dashboard-student-metrics',
          titleAr: 'التلاميذ',
          bodyAr: '...',
        ),
      ],
    );
    final filtered = filterServiceFeatureTour(dashboardTour, flags, registry);
    expect(filtered, isNotNull);
    expect(filtered!.steps.map((step) => step.targetId), [
      'dashboard-student-metrics',
    ]);
  });
}
