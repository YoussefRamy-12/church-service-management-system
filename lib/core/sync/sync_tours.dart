import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across sync pages.
abstract final class SyncTourIds {
  // SyncCenterPage
  static const syncCenterOverview = 'sync-center-overview';

  // SyncConflictPage
  static const syncConflictOverview = 'sync-conflict-overview';
}

/// Guided tour for [SyncCenterPage].
final syncCenterTour = const ScreenTour(
  screenId: 'sync_center',
  steps: const [
    TourStepDef(
      targetId: SyncTourIds.syncCenterOverview,
      titleAr: 'مركز المزامنة',
      bodyAr: 'تابع حالة المزامنة، العمليات المعلقة، وقم بالمزامنة اليدوية عند الحاجة.',
    ),
  ],
);

/// Guided tour for [SyncConflictPage].
final syncConflictTour = const ScreenTour(
  screenId: 'sync_conflicts',
  steps: const [
    TourStepDef(
      targetId: SyncTourIds.syncConflictOverview,
      titleAr: 'تعارضات المزامنة',
      bodyAr: 'راجع التعارضات بين البيانات المحلية والخادم واختر النسخة المعتمدة.',
    ),
  ],
);
