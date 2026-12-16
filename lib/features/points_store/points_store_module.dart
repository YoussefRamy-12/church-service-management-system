import '../../core/features/service_feature.dart';

const pointsStoreFeature = ServiceFeatureDescriptor(
  key: 'points_store',
  labelAr: 'متجر النقاط',
  requiresAny: [
    {'spiritual_notebook', 'bonus_points'},
  ],
  sensitive: true,
  routePrefixes: {
    'settings/points-store/operators',
    'points-store/analytics',
    'points-store/cards',
  },
  navSegments: {
    'settings/points-store/operators',
    'points-store/analytics',
    'points-store/cards',
  },
  dashboardShortcutIds: {'dashboard_points_store'},
  helpFeatureIds: const {},
  tourTargetIds: {
    'points-store-operators',
    'points-store-analytics',
    'points-store-cards',
  },
);

const pointsPosFeature = ServiceFeatureDescriptor(
  key: 'pos',
  labelAr: 'نقطة البيع',
  requiresAny: [
    {'points_store'},
  ],
  sensitive: true,
  routePrefixes: {'points-store/pos'},
  navSegments: {'points-store/pos'},
  dashboardShortcutIds: {'dashboard_points_pos'},
  tourTargetIds: {
    'points-pos-lookup',
    'points-pos-student',
    'points-pos-transactions',
  },
);

const seasonResetFeature = ServiceFeatureDescriptor(
  key: 'season_reset',
  labelAr: 'إعادة تعيين الموسم',
  requiresAny: [
    {'points_store'},
  ],
  sensitive: true,
  routePrefixes: {'points-store/season-reset'},
  navSegments: {'points-store/season-reset'},
  dashboardShortcutIds: {'dashboard_season_reset'},
  tourTargetIds: {
    'points-season-reset-warning',
    'points-season-reset-confirm',
  },
);
