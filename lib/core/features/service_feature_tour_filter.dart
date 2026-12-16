import '../tour/tour_models.dart';
import 'service_feature.dart';

/// Removes tour steps whose feature-owned target is unavailable in this
/// service. Generic/core steps remain intact.
ScreenTour? filterServiceFeatureTour(
  ScreenTour? tour,
  ServiceFeatureSnapshot flags,
  ServiceFeatureRegistry registry,
) {
  if (tour == null) return null;
  final screenKey = registry.featureForTourScreen(tour.screenId);
  if (screenKey != null && !flags.isEnabled(screenKey, registry)) return null;
  final steps = tour.steps.where((step) {
    final key = registry.featureForTourTarget(step.targetId);
    return key == null || flags.isEnabled(key, registry);
  }).toList(growable: false);
  if (steps.isEmpty) return null;
  return ScreenTour(
    screenId: tour.screenId,
    steps: steps,
    rolePredicate: tour.rolePredicate,
  );
}
