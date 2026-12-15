import 'dart:async';

import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

/// Semantic widget category expected inside a [TourTarget] subtree.
enum TourTargetKind {
  button,
  field,
  tab,
  card,
  listRow,
  icon,
}

/// Defines a single step in a [ScreenTour].
class TourStepDef {
  const TourStepDef({
    required this.targetId,
    required this.titleAr,
    required this.bodyAr,
    this.shape = ShapeLightFocus.RRect,
    this.align = ContentAlign.bottom,
    this.beforeStep,
    this.permissionPredicate,
    this.expectedKind,
    this.expectedLabel,
    this.broad = false,
    this.broadReason,
  });

  /// The [TourTarget.id] to highlight.
  final String targetId;

  /// Arabic title shown in the tooltip.
  final String titleAr;

  /// Arabic body text shown in the tooltip.
  final String bodyAr;

  /// Spotlight shape around the target.
  final ShapeLightFocus shape;

  /// Preferred tooltip alignment relative to the target.
  final ContentAlign align;

  /// Optional async hook executed before scrolling to and showing this step.
  final FutureOr<void> Function()? beforeStep;

  /// Optional predicate; if provided and returns `false`, this step is skipped.
  final bool Function()? permissionPredicate;

  /// Optional expected widget kind inside the highlighted target subtree.
  final TourTargetKind? expectedKind;

  /// Optional visible label expected on or inside the highlighted control.
  final String? expectedLabel;

  /// Whether this step intentionally highlights a broad region (>35% area or
  /// tall full-width block). Requires [broadReason] to be non-empty.
  final bool broad;

  /// Written justification required when [broad] is `true`.
  final String? broadReason;
}

/// Defines a guided tour for a specific screen and role.
class ScreenTour {
  const ScreenTour({
    required this.screenId,
    required this.steps,
    this.rolePredicate,
  });

  /// Unique identifier for the screen (e.g. `'home'`, `'members'`).
  final String screenId;

  /// Ordered list of steps in this tour.
  final List<TourStepDef> steps;

  /// Optional predicate receiving the current role; if `false`, the tour is
  /// not eligible for that role.
  final bool Function(String role)? rolePredicate;
}
