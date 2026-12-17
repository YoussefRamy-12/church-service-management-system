import '../../core/features/service_feature.dart';

const bonusPointsFeature = ServiceFeatureDescriptor(
  key: 'bonus_points',
  labelAr: 'نقاط المكافآت',
  sensitive: true,
  routePrefixes: {'bonus-points'},
  navSegments: {'bonus-points'},
  helpFeatureIds: {'bonus_points'},
  tourTargetIds: {
    'bonus-points-student-search',
    'bonus-points-award-form',
    'bonus-points-history',
    'bonus-points-settings',
  },
  tourScreenIds: {'bonus_points'},
);

/// Role and module gate used by the service More menu and desktop navigation.
bool shouldShowBonusPointsNavItem({
  required ServiceFeatureSnapshot featureFlags,
  required ServiceFeatureRegistry featureRegistry,
  required bool hasRoleAccess,
}) =>
    featureFlags.isEnabled('bonus_points', featureRegistry) && hasRoleAccess;
