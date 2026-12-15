import 'package:church_service_management_system/app/design/app_colors.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Viewport / text-scale / brightness combination for tour validation.
class TourValidationConfig {
  const TourValidationConfig({
    required this.viewport,
    required this.textScale,
    required this.brightness,
  });

  final Size viewport;
  final double textScale;
  final Brightness brightness;

  String get viewportLabel =>
      '${viewport.width.toInt()}x${viewport.height.toInt()}';
  String get scaleLabel => textScale.toStringAsFixed(1);
  String get themeLabel => brightness == Brightness.dark ? 'dark' : 'light';
}

/// Core CI validation matrix (fast, catches mobile/tight/desktop/dark bugs).
const coreTourValidationConfigs = <TourValidationConfig>[
  TourValidationConfig(
    viewport: Size(390, 844),
    textScale: 1.0,
    brightness: Brightness.light,
  ),
  TourValidationConfig(
    viewport: Size(390, 844),
    textScale: 1.0,
    brightness: Brightness.dark,
  ),
  TourValidationConfig(
    viewport: Size(320, 642),
    textScale: 1.3,
    brightness: Brightness.light,
  ),
  TourValidationConfig(
    viewport: Size(1280, 800),
    textScale: 1.0,
    brightness: Brightness.light,
  ),
];

/// Remaining matrix combinations (runnable on demand via `--tags tour-full-matrix`).
const remainingTourValidationConfigs = <TourValidationConfig>[
  TourValidationConfig(
    viewport: Size(320, 642),
    textScale: 1.0,
    brightness: Brightness.light,
  ),
  TourValidationConfig(
    viewport: Size(320, 642),
    textScale: 1.0,
    brightness: Brightness.dark,
  ),
  TourValidationConfig(
    viewport: Size(320, 642),
    textScale: 1.3,
    brightness: Brightness.dark,
  ),
  TourValidationConfig(
    viewport: Size(390, 844),
    textScale: 1.3,
    brightness: Brightness.light,
  ),
  TourValidationConfig(
    viewport: Size(390, 844),
    textScale: 1.3,
    brightness: Brightness.dark,
  ),
  TourValidationConfig(
    viewport: Size(1280, 800),
    textScale: 1.0,
    brightness: Brightness.dark,
  ),
  TourValidationConfig(
    viewport: Size(1280, 800),
    textScale: 1.3,
    brightness: Brightness.light,
  ),
  TourValidationConfig(
    viewport: Size(1280, 800),
    textScale: 1.3,
    brightness: Brightness.dark,
  ),
];

/// A single rule violation discovered during tour validation.
class TourViolation {
  const TourViolation({
    required this.screen,
    required this.role,
    required this.viewport,
    required this.scale,
    required this.theme,
    required this.stepId,
    required this.code,
    required this.detail,
  });

  final String screen;
  final String role;
  final String viewport;
  final String scale;
  final String theme;
  final String stepId;
  final String code;
  final String detail;
}

/// Explicit allowlist for reasoned exceptions only. Keep empty unless approved.
const Map<String, String> tourValidationAllowlist = <String, String>{};

String _allowlistKey(TourViolation v) =>
    '${v.screen}|${v.role}|${v.viewport}|${v.scale}|${v.theme}|${v.stepId}|${v.code}';

bool isAllowlistedViolation(TourViolation v) =>
    tourValidationAllowlist.containsKey(_allowlistKey(v));

final RegExp _arabicRegex = RegExp(r'[\u0600-\u06FF]');
final RegExp _snakeIdRegex = RegExp(r'\b[a-z]+_[a-z_]+\b');
final RegExp _kebabIdRegex = RegExp(r'\b[a-z]+-[a-z-]+\b');

/// Validates static V1 text rules for a [TourStepDef].
void validateStaticStepText({
  required String screen,
  required String role,
  required TourValidationConfig config,
  required ScreenTour tour,
  required TourStepDef step,
  required List<TourViolation> out,
}) {
  void add(String code, String detail) {
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: step.targetId,
        code: code,
        detail: detail,
      ),
    );
  }

  final title = step.titleAr.trim();
  final body = step.bodyAr.trim();

  if (title.isEmpty) {
    add('V1_TEXT_EMPTY', 'Title is empty');
  } else {
    if (!_arabicRegex.hasMatch(title)) {
      add('V1_TEXT_NOT_ARABIC', 'Title lacks Arabic text: "$title"');
    }
    if (title.length > 40) {
      add('V1_TEXT_TOO_LONG', 'Title exceeds 40 chars (${title.length}): "$title"');
    }
    if (_looksLikePlaceholder(title, tour.screenId, step.targetId)) {
      add('V1_TEXT_PLACEHOLDER', 'Title looks like placeholder/key: "$title"');
    }
  }

  if (body.isEmpty) {
    add('V1_TEXT_EMPTY', 'Body is empty');
  } else {
    if (!_arabicRegex.hasMatch(body)) {
      add('V1_TEXT_NOT_ARABIC', 'Body lacks Arabic text: "$body"');
    }
    if (body.length > 160) {
      add('V1_TEXT_TOO_LONG', 'Body exceeds 160 chars (${body.length})');
    }
    if (_looksLikePlaceholder(body, tour.screenId, step.targetId)) {
      add('V1_TEXT_PLACEHOLDER', 'Body looks like placeholder/key: "$body"');
    }
  }

  if (step.broad && (step.broadReason == null || step.broadReason!.trim().isEmpty)) {
    add('V4_BROAD_NO_REASON', 'broad: true requires non-empty broadReason');
  }
}

bool _looksLikePlaceholder(String text, String screenId, String targetId) {
  final lower = text.toLowerCase();
  if (lower.contains('todo') ||
      text.contains('إجابة تجريبية') ||
      lower.contains('lorem')) {
    return true;
  }
  if (lower.contains(targetId.toLowerCase()) ||
      lower.contains(screenId.toLowerCase())) {
    return true;
  }
  if (_snakeIdRegex.hasMatch(text) || _kebabIdRegex.hasMatch(text)) {
    return true;
  }
  return false;
}

/// Finds the active tour tooltip [Material] card via its action buttons
/// ('التالي' or 'إنهاء') so screen titles matching [step.titleAr] are never
/// confused with the tooltip.
Finder findActiveTooltipMaterial() {
  final nextFinder = find.text('التالي');
  final finishFinder = find.text('إنهاء');
  final actionText = nextFinder.evaluate().isNotEmpty
      ? nextFinder.last
      : (finishFinder.evaluate().isNotEmpty ? finishFinder.last : null);
  if (actionText == null) return find.byWidgetPredicate((_) => false);
  final materials = find.ancestor(
    of: actionText,
    matching: find.byType(Material),
  );
  // Nearest Material ancestor of 'التالي'/'إنهاء' is the FilledButton's own
  // Material; the second Material ancestor is the tooltip card Material!
  final count = materials.evaluate().length;
  if (count >= 2) {
    return materials.at(1);
  }
  return materials.first;
}

/// Validates rendered V1 text presence & contrast for the active step.
void validateRenderedStepText({
  required WidgetTester tester,
  required String screen,
  required String role,
  required TourValidationConfig config,
  required TourStepDef step,
  required List<TourViolation> out,
}) {
  void add(String code, String detail) {
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: step.targetId,
        code: code,
        detail: detail,
      ),
    );
  }

  final tooltipFinder = findActiveTooltipMaterial();
  if (tooltipFinder.evaluate().isEmpty) {
    add('V3_TOOLTIP_MISSING', 'Tooltip card Material not found');
    return;
  }

  final titleFinder = find.descendant(
    of: tooltipFinder,
    matching: find.text(step.titleAr),
  );
  final bodyFinder = find.descendant(
    of: tooltipFinder,
    matching: find.text(step.bodyAr),
  );

  if (titleFinder.evaluate().isEmpty) {
    add('V1_TEXT_NOT_RENDERED', 'Title text "${step.titleAr}" not found in tooltip');
    return;
  }
  if (bodyFinder.evaluate().isEmpty) {
    add('V1_TEXT_NOT_RENDERED', 'Body text "${step.bodyAr}" not found in tooltip');
    return;
  }

  final titleSize = tester.getSize(titleFinder.first);
  final bodySize = tester.getSize(bodyFinder.first);
  if (titleSize.width <= 0 || titleSize.height <= 0) {
    add('V1_TEXT_NOT_RENDERED', 'Title has zero rendered size: $titleSize');
  }
  if (bodySize.width <= 0 || bodySize.height <= 0) {
    add('V1_TEXT_NOT_RENDERED', 'Body has zero rendered size: $bodySize');
  }

  final tooltipElement = tooltipFinder.evaluate().first;
  final tooltipMaterial = tooltipElement.widget as Material;
  final themeSurface = Theme.of(tooltipElement).colorScheme.surface;
  final bgColor = _resolveOpaqueColor(
    tooltipMaterial.color ?? themeSurface,
    themeSurface,
  );

  _checkTextContrast(
    finder: titleFinder.first,
    label: 'title',
    background: bgColor,
    onViolation: add,
  );
  _checkTextContrast(
    finder: bodyFinder.first,
    label: 'body',
    background: bgColor,
    onViolation: add,
  );
}

void _checkTextContrast({
  required Finder finder,
  required String label,
  required Color background,
  required void Function(String code, String detail) onViolation,
}) {
  final element = finder.evaluate().first;
  final textWidget = element.widget as Text;
  final defaultStyle = DefaultTextStyle.of(element).style;
  final effectiveStyle = defaultStyle.merge(textWidget.style);
  final rawFg = effectiveStyle.color;
  if (rawFg == null) {
    onViolation('V1_TEXT_CONTRAST', 'Resolved $label text color is null');
    return;
  }
  final fg = _resolveOpaqueColor(rawFg, background);
  final ratio = AppColors.contrastRatio(fg, background);
  if (ratio < 4.5) {
    onViolation(
      'V1_TEXT_CONTRAST',
      '$label contrast ${ratio.toStringAsFixed(2)} < 4.5 (fg=$fg, bg=$background)',
    );
  }
}

Color _resolveOpaqueColor(Color color, Color backdrop) {
  if (color.a >= 0.999) return color;
  return Color.alphaBlend(color, backdrop);
}

/// Validates V2 controls on the current step (Skip, Next/Finish, Back).
void validateStepControls({
  required WidgetTester tester,
  required String screen,
  required String role,
  required TourValidationConfig config,
  required TourStepDef step,
  required int stepIndex,
  required int totalSteps,
  required List<TourViolation> out,
}) {
  void add(String code, String detail) {
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: step.targetId,
        code: code,
        detail: detail,
      ),
    );
  }

  final viewportRect = Offset.zero & config.viewport;

  // 1. Always-visible Skip button ("تخطي الجولة") min 48x48.
  final skipText = find.text('تخطي الجولة');
  if (skipText.evaluate().isEmpty) {
    add('V2_SKIP_MISSING', 'Skip button "تخطي الجولة" not found');
  } else if (skipText.hitTestable().evaluate().isEmpty) {
    add('V2_SKIP_NOT_HIT_TESTABLE', 'Skip button "تخطي الجولة" is not hit-testable');
  } else {
    final skipContainer = _findButtonContainer(skipText.first);
    final skipRect = tester.getRect(skipContainer);
    if (!_rectInside(skipRect, viewportRect, tolerance: 0.5)) {
      add('V2_SKIP_OUT_OF_BOUNDS', 'Skip rect $skipRect outside viewport $viewportRect');
    }
    if (skipRect.width < 47.9 || skipRect.height < 47.9) {
      add(
        'V2_SKIP_TOO_SMALL',
        'Skip tap target ${skipRect.size} is smaller than 48x48',
      );
    }
  }

  // 2. Next ('التالي') or Finish ('إنهاء') button, hit-testable >= 44x44.
  final isLast = stepIndex == totalSteps - 1;
  final expectedLabel = isLast ? 'إنهاء' : 'التالي';
  final primaryText = find.text(expectedLabel);
  if (primaryText.evaluate().isEmpty) {
    add('V2_NEXT_MISSING', 'Expected "$expectedLabel" button not found');
  } else if (primaryText.last.hitTestable().evaluate().isEmpty) {
    add(
      'V2_NEXT_NOT_HIT_TESTABLE',
      '"$expectedLabel" button is not hit-testable',
    );
  } else {
    final primaryBtn = _findButtonContainer(primaryText.last);
    final primaryRect = tester.getRect(primaryBtn);
    if (!_rectInside(primaryRect, viewportRect, tolerance: 0.5)) {
      add(
        'V2_NEXT_OUT_OF_BOUNDS',
        '"$expectedLabel" rect $primaryRect outside viewport $viewportRect',
      );
    }
    if (primaryRect.width < 43.9 || primaryRect.height < 43.9) {
      add(
        'V2_NEXT_TOO_SMALL',
        '"$expectedLabel" size ${primaryRect.size} is smaller than 44x44',
      );
    }
  }

  // Ensure wrong finish/next label is not shown.
  if (isLast && find.text('التالي').evaluate().isNotEmpty) {
    add('V2_FINISH_LABEL', 'Last step shows "التالي" instead of "إنهاء"');
  }

  // 3. Back ('السابق') button on every step except the first.
  final backText = find.text('السابق');
  if (stepIndex == 0) {
    if (backText.evaluate().isNotEmpty) {
      add('V2_BACK_ON_FIRST', 'Back button "السابق" should not appear on first step');
    }
  } else {
    if (backText.evaluate().isEmpty) {
      add('V2_BACK_MISSING', 'Back button "السابق" missing on step ${stepIndex + 1}');
    } else if (backText.last.hitTestable().evaluate().isEmpty) {
      add('V2_BACK_NOT_HIT_TESTABLE', 'Back button "السابق" is not hit-testable');
    } else {
      final backRect = tester.getRect(_findButtonContainer(backText.last));
      if (!_rectInside(backRect, viewportRect, tolerance: 0.5)) {
        add('V2_BACK_OUT_OF_BOUNDS', 'Back rect $backRect outside viewport $viewportRect');
      }
    }
  }
}

Finder _findButtonContainer(Finder textFinder) {
  final buttonAncestors = find.ancestor(
    of: textFinder,
    matching: find.byWidgetPredicate(
      (w) =>
          w is FilledButton ||
          w is TextButton ||
          w is ElevatedButton ||
          w is OutlinedButton ||
          w is InkWell,
    ),
  );
  if (buttonAncestors.evaluate().isNotEmpty) {
    return buttonAncestors.first;
  }
  return textFinder;
}

/// Validates V3 tooltip bounds, safe area, skip clearance, and target overlap.
void validateTooltipGeometry({
  required WidgetTester tester,
  required String screen,
  required String role,
  required TourValidationConfig config,
  required TourStepDef step,
  required GlobalKey? targetKey,
  required List<TourViolation> out,
}) {
  void add(String code, String detail) {
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: step.targetId,
        code: code,
        detail: detail,
      ),
    );
  }

  final tooltipFinder = findActiveTooltipMaterial();
  if (tooltipFinder.evaluate().isEmpty) {
    add('V3_TOOLTIP_MISSING', 'Tooltip Material container not found');
    return;
  }

  final tooltipRect = tester.getRect(tooltipFinder);
  final element = tooltipFinder.evaluate().first;
  final mediaPadding = MediaQuery.maybePaddingOf(element) ?? EdgeInsets.zero;
  final safeViewport = Rect.fromLTRB(
    mediaPadding.left,
    mediaPadding.top,
    config.viewport.width - mediaPadding.right,
    config.viewport.height - mediaPadding.bottom,
  );

  if (!_rectInside(tooltipRect, safeViewport, tolerance: 1.0)) {
    add(
      'V3_TOOLTIP_OUT_OF_BOUNDS',
      'Tooltip $tooltipRect exceeds safe viewport $safeViewport',
    );
  }

  // Must not cover the Skip button ("تخطي الجولة").
  final skipText = find.text('تخطي الجولة');
  if (skipText.evaluate().isNotEmpty) {
    final skipRect = tester.getRect(_findButtonContainer(skipText.first));
    final overlap = tooltipRect.intersect(skipRect);
    if (overlap.width > 1.0 && overlap.height > 1.0) {
      add(
        'V3_TOOLTIP_COVERS_SKIP',
        'Tooltip $tooltipRect overlaps Skip button $skipRect',
      );
    }
  }

  // Must not overlap the highlighted target by more than a small margin (4px).
  final targetCtx = targetKey?.currentContext;
  if (targetCtx != null) {
    final ro = targetCtx.findRenderObject();
    if (ro is RenderBox && ro.attached) {
      final targetRect = ro.localToGlobal(Offset.zero) & ro.size;
      final overlap = tooltipRect.intersect(targetRect);
      if (overlap.width > 4.0 && overlap.height > 4.0) {
        add(
          'V3_TOOLTIP_OVERLAPS_TARGET',
          'Tooltip $tooltipRect overlaps target $targetRect by '
          '${overlap.width.toStringAsFixed(1)}x${overlap.height.toStringAsFixed(1)}',
        );
      }
    }
  }
}

/// Validates V4 highlight target size, visibility, specificity, kind, and label.
void validateTargetHighlight({
  required WidgetTester tester,
  required String screen,
  required String role,
  required TourValidationConfig config,
  required TourStepDef step,
  required GlobalKey? targetKey,
  required List<TourViolation> out,
}) {
  void add(String code, String detail) {
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: step.targetId,
        code: code,
        detail: detail,
      ),
    );
  }

  final ctx = targetKey?.currentContext;
  if (ctx == null) {
    add('V5_DEAD_STEP', 'Target context is null when step is shown');
    return;
  }
  final ro = ctx.findRenderObject();
  if (ro is! RenderBox || !ro.attached || ro.size.isEmpty) {
    add('V5_DEAD_STEP', 'Target render box is missing or empty');
    return;
  }

  final rect = ro.localToGlobal(Offset.zero) & ro.size;
  if (rect.width < 24.0 || rect.height < 24.0) {
    add('V4_TARGET_TOO_SMALL', 'Target size ${rect.size} is < 24x24');
  }

  final viewportRect = Offset.zero & config.viewport;
  if (!_rectInside(rect, viewportRect, tolerance: 1.0)) {
    add(
      'V4_TARGET_NOT_VISIBLE',
      'Target $rect is not fully inside viewport $viewportRect after scroll',
    );
  }

  // Specificity rules unless step.broad is true with a written reason.
  final viewportArea = config.viewport.width * config.viewport.height;
  final targetArea = rect.width * rect.height;
  final areaRatio = targetArea / viewportArea;
  final isFullWidthTallBlock =
      rect.width >= config.viewport.width * 0.75 &&
      rect.height > config.viewport.height * 0.25;

  if (!step.broad) {
    if (areaRatio > 0.35) {
      add(
        'V4_TARGET_TOO_BROAD',
        'Target area ${(areaRatio * 100).toStringAsFixed(1)}% > 35% of viewport ($rect)',
      );
    } else if (isFullWidthTallBlock) {
      add(
        'V4_TARGET_TOO_BROAD',
        'Target is a wide tall block ${rect.width.toInt()}x${rect.height.toInt()} '
        '(>25% of ${config.viewport.height.toInt()}h viewport)',
      );
    }
  }

  if (step.expectedKind != null && !_subtreeMatchesKind(ctx, step.expectedKind!)) {
    add(
      'V4_TARGET_WRONG_KIND',
      'Target subtree does not contain expected ${step.expectedKind!.name}',
    );
  }

  if (step.expectedLabel != null &&
      step.expectedLabel!.trim().isNotEmpty &&
      !_subtreeContainsLabel(ctx, step.expectedLabel!.trim())) {
    add(
      'V4_TARGET_WRONG_LABEL',
      'Target subtree does not contain expected label "${step.expectedLabel}"',
    );
  }
}

bool _rectInside(Rect inner, Rect outer, {double tolerance = 0.5}) {
  return inner.left >= outer.left - tolerance &&
      inner.top >= outer.top - tolerance &&
      inner.right <= outer.right + tolerance &&
      inner.bottom <= outer.bottom + tolerance;
}

bool _subtreeMatchesKind(BuildContext root, TourTargetKind kind) {
  var found = false;
  void visit(Element element) {
    if (found) return;
    final w = element.widget;
    final matches = switch (kind) {
      TourTargetKind.button =>
        w is ButtonStyleButton ||
            w is IconButton ||
            w is FloatingActionButton ||
            w is PopupMenuButton ||
            w is MenuAnchor ||
            w is SegmentedButton ||
            w is ActionChip ||
            (w is InkWell && (w.onTap != null || w.onLongPress != null)) ||
            (w is GestureDetector && w.onTap != null),
      TourTargetKind.field =>
        w is TextField ||
            w is TextFormField ||
            w is EditableText ||
            w is DropdownButton ||
            w is InputDecorator ||
            w is SearchBar,
      TourTargetKind.tab =>
        w is Tab ||
            w is TabBar ||
            w is NavigationBar ||
            w is NavigationDestination ||
            w is ChoiceChip ||
            w is FilterChip ||
            w is SegmentedButton,
      TourTargetKind.card =>
        w is Card ||
            (w is DecoratedBox && w.decoration is BoxDecoration) ||
            (w is Material &&
                (w.elevation > 0 || w.shape != null)),
      TourTargetKind.listRow =>
        w is ListTile ||
            w is DataRow ||
            w is Card ||
            w is InkWell ||
            (w is Row && _hasAncestor<DataTable>(root)),
      TourTargetKind.icon => w is Icon || w is IconButton,
    };
    if (matches) {
      found = true;
      return;
    }
    element.visitChildren(visit);
  }

  (root as Element).visitChildren(visit);
  return found;
}

bool _hasAncestor<T extends Widget>(BuildContext context) =>
    context.findAncestorWidgetOfExactType<T>() != null;

bool _subtreeContainsLabel(BuildContext root, String expectedLabel) {
  var found = false;
  void visit(Element element) {
    if (found) return;
    final w = element.widget;
    if (w is Text && (w.data ?? '').contains(expectedLabel)) {
      found = true;
      return;
    }
    if (w is RichText && w.text.toPlainText().contains(expectedLabel)) {
      found = true;
      return;
    }
    if (w is Tooltip && w.message != null && w.message!.contains(expectedLabel)) {
      found = true;
      return;
    }
    if (w is Semantics &&
        w.properties.label != null &&
        w.properties.label!.contains(expectedLabel)) {
      found = true;
      return;
    }
    if (w is InputDecorator) {
      final dec = w.decoration;
      if ((dec.labelText ?? '').contains(expectedLabel) ||
          (dec.hintText ?? '').contains(expectedLabel)) {
        found = true;
        return;
      }
    }
    if (w is TextField) {
      final dec = w.decoration;
      if (dec != null &&
          ((dec.labelText ?? '').contains(expectedLabel) ||
              (dec.hintText ?? '').contains(expectedLabel))) {
        found = true;
        return;
      }
    }
    element.visitChildren(visit);
  }

  (root as Element).visitChildren(visit);
  return found;
}

/// Validates V6 role-gating rules across all tours.
void validateRoleGates({
  required List<TourViolation> out,
  required ScreenTour serviceSettingsTour,
  required ScreenTour exportTour,
  required ScreenTour graduationTour,
  required ScreenTour Function(String role) servantsTourForRole,
  required ScreenTour structureSettingsTour,
  required ScreenTour meetingSchedulesTour,
  required ScreenTour reportsTour,
  required ScreenTour systemAdminHomeTour,
  required ScreenTour servantRegistrationRequestsTour,
  required ScreenTour spiritualNotebookSettingsTour,
}) {
  void checkDenied(
    ScreenTour tour,
    String role,
    String detail,
  ) {
    final allowed = tour.rolePredicate?.call(role) ?? true;
    if (allowed) {
      out.add(
        TourViolation(
          screen: tour.screenId,
          role: role,
          viewport: '-',
          scale: '-',
          theme: '-',
          stepId: '*',
          code: 'V6_ROLE_GATE',
          detail: detail,
        ),
      );
    }
  }

  // overall_helper has no Service Settings tour
  checkDenied(
    serviceSettingsTour,
    'overall_helper',
    'overall_helper must not see service_settings tour',
  );
  for (final role in ['stage_leader', 'class_leader', 'class_servant']) {
    checkDenied(
      serviceSettingsTour,
      role,
      '$role must not see service_settings tour',
    );
    checkDenied(exportTour, role, '$role must not see export tour');
    checkDenied(graduationTour, role, '$role must not see graduation tour');
    checkDenied(
      structureSettingsTour,
      role,
      '$role must not see structure_settings tour',
    );
    checkDenied(
      meetingSchedulesTour,
      role,
      '$role must not see attendance_meeting_schedules tour',
    );
    checkDenied(
      spiritualNotebookSettingsTour,
      role,
      '$role must not see spiritual_notebook_settings tour',
    );
  }
  checkDenied(
    reportsTour,
    'class_servant',
    'class_servant must not see reports tour',
  );
  for (final role in [
    'overall_leader',
    'overall_helper',
    'stage_leader',
    'class_leader',
    'class_servant',
  ]) {
    checkDenied(
      systemAdminHomeTour,
      role,
      '$role must not see system_admin_home tour',
    );
    checkDenied(
      servantRegistrationRequestsTour,
      role,
      '$role must not see servant_registration_requests tour',
    );
  }

  // class_leader Servants tour is read-only (no add servant step).
  final classLeaderServants = servantsTourForRole('class_leader');
  final addStep = classLeaderServants.steps
      .where((s) => s.targetId == 'servants_add_button')
      .toList();
  for (final step in addStep) {
    if (step.permissionPredicate?.call() ?? true) {
      out.add(
        const TourViolation(
          screen: 'servants',
          role: 'class_leader',
          viewport: '-',
          scale: '-',
          theme: '-',
          stepId: 'servants_add_button',
          code: 'V6_ROLE_GATE',
          detail: 'class_leader servants tour must be read-only (no add step)',
        ),
      );
    }
  }
}

/// Formats a compact summary (by code & by screen) and the full violation table.
String formatViolationReport(List<TourViolation> violations) {
  final active = violations.where((v) => !isAllowlistedViolation(v)).toList();
  if (active.isEmpty) return 'All tour validation checks passed (0 violations).';

  final byCode = <String, int>{};
  final byScreen = <String, int>{};
  for (final v in active) {
    byCode[v.code] = (byCode[v.code] ?? 0) + 1;
    byScreen[v.screen] = (byScreen[v.screen] ?? 0) + 1;
  }

  final buf = StringBuffer()
    ..writeln('=== TOUR VALIDATION VIOLATIONS (${active.length} total) ===')
    ..writeln('')
    ..writeln('--- Counts by Code ---');
  final sortedCodes = byCode.keys.toList()..sort();
  for (final code in sortedCodes) {
    buf.writeln('  $code: ${byCode[code]}');
  }

  buf
    ..writeln('')
    ..writeln('--- Counts by Screen ---');
  final sortedScreens = byScreen.keys.toList()..sort();
  for (final screen in sortedScreens) {
    buf.writeln('  $screen: ${byScreen[screen]}');
  }

  buf
    ..writeln('')
    ..writeln('--- Full Violation Table ---')
    ..writeln(
      'screen | role | viewport | scale | theme | step_id | code | detail',
    );
  for (final v in active) {
    buf.writeln(
      '${v.screen} | ${v.role} | ${v.viewport} | ${v.scale} | ${v.theme} | '
      '${v.stepId} | ${v.code} | ${v.detail.replaceAll('\n', ' ')}',
    );
  }

  final allowlistedCount = violations.length - active.length;
  if (allowlistedCount > 0) {
    buf.writeln('\nAllowlisted exceptions skipped: $allowlistedCount');
  }
  return buf.toString();
}
