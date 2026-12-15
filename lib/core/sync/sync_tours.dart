import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across sync pages.
abstract final class SyncTourIds {
  // SyncCenterPage
  static const syncCenterOverview = 'sync-center-overview';
  static const syncPendingCard = 'sync-center-pending-card';
  static const syncNowButton = 'sync-center-sync-now';

  // SyncConflictPage
  static const syncConflictOverview = 'sync-conflict-overview';
  static const syncConflictsFirstItem = 'sync-conflict-first-item';
  static const syncConflictsRetryAllButton = 'sync-conflict-retry-all';
}

/// Guided tour for [SyncCenterPage].
const syncCenterTour = ScreenTour(
  screenId: 'sync_center',
  steps: [
    TourStepDef(
      targetId: SyncTourIds.syncCenterOverview,
      titleAr: 'مركز المزامنة',
      bodyAr: 'تابع حالة المزامنة، العمليات المعلقة، وقم بالمزامنة اليدوية عند الحاجة.',
      expectedLabel: 'مركز المزامنة',
    ),
    TourStepDef(
      targetId: SyncTourIds.syncPendingCard,
      titleAr: 'العمليات المعلقة',
      bodyAr: 'يعرض عدد التغييرات المحلية التي تنتظر المزامنة مع الخادم.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: SyncTourIds.syncNowButton,
      titleAr: 'مزامنة الآن',
      bodyAr: 'اضغط هنا لبدء مزامنة البيانات المعلقة مع الخادم فوراً.',
      expectedKind: TourTargetKind.button,
    ),
  ],
);

/// Guided tour for [SyncConflictPage].
const syncConflictTour = ScreenTour(
  screenId: 'sync_conflicts',
  steps: [
    TourStepDef(
      targetId: SyncTourIds.syncConflictOverview,
      titleAr: 'تعارضات المزامنة',
      bodyAr: 'راجع التعارضات بين البيانات المحلية والخادم واختر النسخة المعتمدة.',
      expectedLabel: 'تعارضات المزامنة',
    ),
    TourStepDef(
      targetId: SyncTourIds.syncConflictsFirstItem,
      titleAr: 'تفاصيل التعارض',
      bodyAr: 'يعرض السجل المتعارض مع خيارات إعادة المحاولة أو التجاهل.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: SyncTourIds.syncConflictsRetryAllButton,
      titleAr: 'إعادة محاولة الكل',
      bodyAr: 'اضغط هنا لإعادة محاولة مزامنة جميع التعارضات دفعة واحدة.',
      expectedKind: TourTargetKind.icon,
    ),
  ],
);
