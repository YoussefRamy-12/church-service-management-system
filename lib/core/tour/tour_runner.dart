import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import 'tour_models.dart';
import 'tour_preferences.dart';
import 'tour_registry.dart';

class _QueuedTour {
  const _QueuedTour({
    required this.context,
    required this.tour,
    required this.role,
    required this.forceReplay,
  });

  final BuildContext context;
  final ScreenTour tour;
  final String role;
  final bool forceReplay;
}

/// Runs [ScreenTour]s using [TutorialCoachMark] with a single active tour,
/// FIFO queue, and all 6 escape guarantees.
class TourRunner with WidgetsBindingObserver {
  TourRunner({
    required this.preferences,
    this.watchdogDuration = const Duration(seconds: 2),
    this.onStepError,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final TourPreferences preferences;
  final Duration watchdogDuration;
  final void Function(Object error, StackTrace stackTrace)? onStepError;

  final Queue<_QueuedTour> _queue = Queue<_QueuedTour>();
  bool _isRunning = false;
  bool _isDisposed = false;
  bool _isProcessingQueue = false;
  String? _activeScreenId;
  String? _activeRole;
  DateTime? _lastTourFinishedAt;
  int _queueGeneration = 0;
  static const Duration _betweenToursCooldown = Duration(milliseconds: 900);
  VoidCallback? _activeCompletion;
  bool Function(KeyEvent)? _activeKeyHandler;
  GlobalKey<_TourEscapeOverlayState>? _escapeOverlayKey;

  TutorialCoachMark? _activeCoachMark;
  OverlayEntry? _escapeOverlayEntry;
  Timer? _watchdogTimer;
  bool _controlsVisible = false;
  Size? _activeScreenSize;
  BuildContext? _activeContext;

  bool get isRunning => _isRunning;

  /// Enqueues [tour] to run on [context] for [role].
  ///
  /// If [forceReplay] is `true`, the seen flag is cleared first and the tour
  /// runs even if `autoToursEnabled` is `false`.
  Future<void> enqueue(
    BuildContext context,
    ScreenTour tour, {
    required String role,
    bool forceReplay = false,
  }) async {
    if (_isDisposed) return;

    final replayRequested = await preferences.consumeReplayNextTour();
    final shouldForceReplay = forceReplay || replayRequested;

    if (!context.mounted) return;

    if (tour.rolePredicate != null && !tour.rolePredicate!(role)) {
      return;
    }

    final alreadyQueued =
        (_activeScreenId == tour.screenId && _activeRole == role) ||
        _queue.any(
          (item) => item.tour.screenId == tour.screenId && item.role == role,
        );
    if (alreadyQueued) return;

    if (shouldForceReplay) {
      await preferences.clearSeen(tour.screenId, role);
    } else {
      if (!preferences.autoToursEnabled) return;
      if (preferences.isSeen(tour.screenId, role)) return;
    }

    if (!context.mounted) return;

    _queue.add(_QueuedTour(
      context: context,
      tour: tour,
      role: role,
      forceReplay: shouldForceReplay,
    ));

    if (!_isRunning) {
      // Queue the tour without tying the caller's Future to user interaction.
      // Replay buttons and post-frame startup callbacks must return immediately.
      unawaited(_processQueue());
    }
  }

  /// Dismisses the currently active tour (if any) and clears pending tours.
  void cancelAll() {
    _queueGeneration++;
    _queue.clear();
    _finishActiveTour();
  }

  /// Disposes the runner, cancelling any active tour and removing observers.
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    cancelAll();
  }

  @override
  void didChangeMetrics() {
    if (!_isRunning || _activeContext == null) return;
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    if (view == null) return;
    final newSize = view.physicalSize / view.devicePixelRatio;
    if (_activeScreenSize != null && _activeScreenSize != newSize) {
      _finishActiveTour();
    }
  }

  /// Consumes the platform/system Back action while a tour is active.
  ///
  /// The route remains in place; Back dismisses the tour rather than
  /// navigating away from the screen underneath it.
  @override
  Future<bool> didPopRoute() async {
    if (!_isRunning) return false;
    _finishActiveTour();
    return true;
  }

  // Keep one processor across awaits so replay cannot race overlay teardown.
  // enqueue() acknowledges scheduling; this processor owns the user-driven lifetime.
  Future<void> _processQueue() async {
    if (_isDisposed || _isRunning || _isProcessingQueue) return;
    _isProcessingQueue = true;

    try {
      while (_queue.isNotEmpty && !_isDisposed) {
        final next = _queue.removeFirst();
        final queueGeneration = _queueGeneration;
        final lastFinished = _lastTourFinishedAt;
        if (!next.forceReplay && lastFinished != null) {
          final remaining =
              _betweenToursCooldown - DateTime.now().difference(lastFinished);
          if (remaining > Duration.zero) await Future<void>.delayed(remaining);
        }
        if (queueGeneration != _queueGeneration) continue;
        if (!next.context.mounted) continue;
        if (!next.forceReplay &&
            (!preferences.autoToursEnabled ||
                preferences.isSeen(next.tour.screenId, next.role))) {
          continue;
        }

        _isRunning = true;
        _activeScreenId = next.tour.screenId;
        _activeRole = next.role;
        await _runTour(next);
        _lastTourFinishedAt = DateTime.now();
        _activeScreenId = null;
        _activeRole = null;
      }
    } finally {
      _isProcessingQueue = false;
      // An enqueue can arrive while the active processor is unwinding.
      if (!_isDisposed && !_isRunning && _queue.isNotEmpty) {
        unawaited(_processQueue());
      }
    }
  }

  Future<void> _runTour(_QueuedTour item) async {
    final context = item.context;
    final tour = item.tour;
    final registry = TourRegistryScope.maybeOf(context);
    if (registry == null || !context.mounted) {
      _isRunning = false;
      return;
    }

    final resolvedSteps = <_ResolvedStep>[];
    for (final step in tour.steps) {
      if (!_isRunning || _isDisposed || !context.mounted) break;
      if (step.permissionPredicate != null && !step.permissionPredicate!()) {
        continue;
      }

      if (step.beforeStep != null) {
        try {
          await step.beforeStep!();
          await WidgetsBinding.instance.endOfFrame;
        } catch (e, st) {
          onStepError?.call(e, st);
          continue;
        }
      }

      if (!context.mounted) break;
      final key = registry.getKey(step.targetId);
      final targetContext = key?.currentContext;
      if (key == null || targetContext == null) {
        continue;
      }

      final renderObj = targetContext.findRenderObject();
      if (renderObj is! RenderBox || !renderObj.attached || renderObj.size.isEmpty) {
        continue;
      }

      resolvedSteps.add(_ResolvedStep(step: step, key: key));
    }

    if (resolvedSteps.isEmpty || !_isRunning || _isDisposed || !context.mounted) {
      _isRunning = false;
      return;
    }

    _activeContext = context;
    _activeScreenSize = MediaQuery.sizeOf(context);

    final completer = Completer<void>();

    void completeTour() {
      if (completer.isCompleted) return;

      // Complete first so TutorialCoachMark.finish() can safely invoke
      // onFinish without recursively completing this tour.
      completer.complete();
      final coachMark = _activeCoachMark;
      _activeCoachMark = null;
      coachMark?.finish();
      _cleanupActiveResources();
    }

    _activeCompletion = completeTour;
    bool handleEscape(KeyEvent event) {
      if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        completeTour();
        return true;
      }
      return false;
    }

    _activeKeyHandler = handleEscape;
    HardwareKeyboard.instance.addHandler(handleEscape);

    final stepsByTargetId = <String, _ResolvedStep>{
      for (final r in resolvedSteps) r.step.targetId: r,
    };

    final targets = <TargetFocus>[];
    for (var i = 0; i < resolvedSteps.length; i++) {
      final resolved = resolvedSteps[i];
      targets.add(
        _buildTargetFocus(
          resolved: resolved,
          index: i,
          total: resolvedSteps.length,
          onSkip: completeTour,
        ),
      );
    }

    _installEscapeOverlay(
      context: context,
      onSkip: completeTour,
    );

    _startWatchdog(onTimeout: completeTour);

    // Persist as soon as the tour is about to become visible, not when
    // the user finishes or skips it. Replay clears this flag in enqueue().
    await preferences.markSeen(tour.screenId, item.role);
    if (!_isRunning || _isDisposed || !context.mounted) {
      completeTour();
      _isRunning = false;
      return;
    }

    final coachMark = TutorialCoachMark(
      targets: targets,
      hideSkip: true,
      pulseEnable: false,
      paddingFocus: 4,
      focusAnimationDuration: const Duration(milliseconds: 220),
      unFocusAnimationDuration: const Duration(milliseconds: 180),
      colorShadow: Colors.black,
      opacityShadow: 0.72,
      beforeFocus: (target) async {
        final resolved = stepsByTargetId[target.identify];
        if (resolved == null || !_isRunning || _isDisposed || !context.mounted) {
          return;
        }
        if (resolved.step.beforeStep != null) {
          try {
            await resolved.step.beforeStep!();
            await WidgetsBinding.instance.endOfFrame;
          } catch (e, st) {
            onStepError?.call(e, st);
          }
        }
        final targetCtx = resolved.key.currentContext;
        if (targetCtx != null && targetCtx.mounted) {
          try {
            await Scrollable.ensureVisible(
              targetCtx,
              duration: const Duration(milliseconds: 180),
              alignment: 0.5,
            );
            await WidgetsBinding.instance.endOfFrame;
          } catch (_) {
            // Target may not be inside a Scrollable; safe to ignore.
          }
        }
      },
      onFinish: completeTour,
      onSkip: () {
        completeTour();
        return true;
      },
    );
    _activeCoachMark = coachMark;
    coachMark.show(context: context, rootOverlay: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed && _isRunning && context.mounted) {
        _installEscapeOverlay(context: context, onSkip: completeTour);
      }
    });

    await completer.future;
    _isRunning = false;
  }

  TargetFocus _buildTargetFocus({
    required _ResolvedStep resolved,
    required int index,
    required int total,
    required VoidCallback onSkip,
  }) {
    final step = resolved.step;

    return TargetFocus(
      identify: step.targetId,
      keyTarget: resolved.key,
      shape: step.shape,
      paddingFocus: 4,
      enableTargetTab: false,
      enableOverlayTab: false,
      contents: [
        TargetContent(
          align: ContentAlign.custom,
          customPosition: CustomTargetContentPosition(
            top: 0,
            bottom: 0,
            left: 0,
            right: 0,
          ),
          padding: EdgeInsets.zero,
          builder: (ctx, controller) {
            _markControlsVisible();
            return _TourTooltipPositioner(
              targetKey: resolved.key,
              preferredAlign: step.align,
              child: _TourTooltipCard(
                step: step,
                index: index,
                total: total,
                onSkip: onSkip,
                onPrevious: () {
                  _resetWatchdog(onTimeout: onSkip);
                  controller.previous();
                },
                onNext: () {
                  _resetWatchdog(onTimeout: onSkip);
                  controller.next();
                },
              ),
            );
          },
        ),
      ],
    );
  }

  void _installEscapeOverlay({
    required BuildContext context,
    required VoidCallback onSkip,
  }) {
    _escapeOverlayEntry?.remove();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final escapeKey = GlobalKey<_TourEscapeOverlayState>();
    _escapeOverlayKey = escapeKey;
    _escapeOverlayEntry = OverlayEntry(
      builder: (_) => _TourEscapeOverlay(
        key: escapeKey,
        onSkip: onSkip,
      ),
    );

    overlay.insert(_escapeOverlayEntry!);
    escapeKey.currentState?.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(_escapeOverlayKey, escapeKey)) {
        escapeKey.currentState?.requestFocus();
      }
    });
  }

  void _startWatchdog({required VoidCallback onTimeout}) {
    _controlsVisible = false;
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(watchdogDuration, () {
      if (!_controlsVisible && _isRunning) {
        onTimeout();
      }
    });
  }

  void _resetWatchdog({required VoidCallback onTimeout}) {
    _startWatchdog(onTimeout: onTimeout);
  }

  void _markControlsVisible() {
    _controlsVisible = true;
    _watchdogTimer?.cancel();
  }

  void _finishActiveTour() {
    final complete = _activeCompletion;
    if (complete != null) {
      complete();
    } else {
      final coachMark = _activeCoachMark;
      _activeCoachMark = null;
      coachMark?.finish();
      _cleanupActiveResources();
    }
    _isRunning = false;
  }

  void _cleanupActiveResources() {
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _escapeOverlayEntry?.remove();
    _escapeOverlayEntry = null;
    _escapeOverlayKey = null;
    final keyHandler = _activeKeyHandler;
    if (keyHandler != null) {
      HardwareKeyboard.instance.removeHandler(keyHandler);
      _activeKeyHandler = null;
    }
    _activeCompletion = null;
    _activeCoachMark = null;
    _activeContext = null;
    _activeScreenSize = null;
  }
}


/// Escape controls are hosted in the root overlay so keyboard focus remains
/// available above the coach-mark barrier. The focus node is owned by this
/// widget and is explicitly requested both before and after the first frame.
class _TourEscapeOverlay extends StatefulWidget {
  const _TourEscapeOverlay({super.key, required this.onSkip});

  final VoidCallback onSkip;

  @override
  State<_TourEscapeOverlay> createState() => _TourEscapeOverlayState();
}

class _TourEscapeOverlayState extends State<_TourEscapeOverlay> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'Tour escape controls');

  void requestFocus() {
    if (mounted) _focusNode.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onSkip();
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (_, event) {
          if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onSkip();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: SafeArea(
          child: Align(
            alignment: AlignmentDirectional.topEnd,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                color: scheme.surface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(24),
                elevation: 4,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: widget.onSkip,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          'تخطي الجولة',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (Router.maybeOf(context) != null) {
      return BackButtonListener(
        onBackButtonPressed: () async {
          widget.onSkip();
          return true;
        },
        child: content,
      );
    }
    return content;
  }
}

/// Positions the tour tooltip strictly inside the safe viewport without
/// overlapping the Skip pill or the highlighted target.
class _TourTooltipPositioner extends StatelessWidget {
  const _TourTooltipPositioner({
    required this.targetKey,
    required this.preferredAlign,
    required this.child,
  });

  final GlobalKey targetKey;
  final ContentAlign preferredAlign;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenSize = media.size;
    final viewPadding = media.padding;

    final box = targetKey.currentContext?.findRenderObject() as RenderBox?;
    final targetRect = (box != null && box.attached)
        ? (box.localToGlobal(Offset.zero) & box.size)
        : Rect.fromCenter(
            center: screenSize.center(Offset.zero),
            width: 0,
            height: 0,
          );

    // Reserve top space for the always-visible "تخطي الجولة" pill.
    const skipSafeClearance = 76.0;
    const edgeMargin = 12.0;
    const targetGap = 12.0;

    final safeTop = viewPadding.top + skipSafeClearance;
    final safeBottom =
        math.max(safeTop + 80.0, screenSize.height - viewPadding.bottom - edgeMargin);
    final safeLeft = viewPadding.left + edgeMargin;
    final safeRight =
        math.max(safeLeft + 160.0, screenSize.width - viewPadding.right - edgeMargin);

    final maxCardWidth = math.min(360.0, safeRight - safeLeft);

    final belowTop = math.max(targetRect.bottom + targetGap, safeTop);
    final spaceBelow = math.max(0.0, safeBottom - belowTop);

    final aboveBottom = math.min(targetRect.top - targetGap, safeBottom);
    final spaceAbove = math.max(0.0, aboveBottom - safeTop);

    final spaceLeft = math.max(0.0, (targetRect.left - targetGap) - safeLeft);
    final spaceRight = math.max(0.0, safeRight - (targetRect.right + targetGap));

    double? top;
    double? bottom;
    double? left;
    double? right;
    double maxHeight;
    double effectiveMaxWidth = maxCardWidth;

    final bool preferTop = preferredAlign == ContentAlign.top;
    if (preferTop && spaceAbove >= 140) {
      bottom = screenSize.height - aboveBottom;
      maxHeight = spaceAbove;
    } else if (!preferTop && spaceBelow >= 140) {
      top = belowTop;
      maxHeight = spaceBelow;
    } else if (spaceBelow >= spaceAbove && spaceBelow >= 120) {
      top = belowTop;
      maxHeight = spaceBelow;
    } else if (spaceAbove >= 120) {
      bottom = screenSize.height - aboveBottom;
      maxHeight = spaceAbove;
    } else if (math.max(spaceLeft, spaceRight) >= 200) {
      if (spaceRight >= spaceLeft) {
        left = targetRect.right + targetGap;
        effectiveMaxWidth = math.min(360.0, safeRight - left);
      } else {
        right = screenSize.width - (targetRect.left - targetGap);
        effectiveMaxWidth = math.min(360.0, spaceLeft);
      }
      top = safeTop;
      maxHeight = safeBottom - safeTop;
    } else if (spaceBelow >= spaceAbove) {
      bottom = screenSize.height - safeBottom;
      maxHeight = math.min(180.0, safeBottom - safeTop);
    } else {
      top = safeTop;
      maxHeight = math.min(180.0, safeBottom - safeTop);
    }

    maxHeight = math.min(maxHeight, screenSize.height * 0.55);

    if (left == null && right == null) {
      final minLeft = safeLeft;
      final maxLeft = math.max(safeLeft, safeRight - effectiveMaxWidth);
      left = (targetRect.center.dx - effectiveMaxWidth / 2)
          .clamp(minLeft, maxLeft);
    }

    return Stack(
      children: [
        Positioned(
          top: top,
          bottom: bottom,
          left: left,
          right: right,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: effectiveMaxWidth,
                maxHeight: maxHeight,
              ),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _TourTooltipCard extends StatelessWidget {
  const _TourTooltipCard({
    required this.step,
    required this.index,
    required this.total,
    required this.onSkip,
    required this.onPrevious,
    required this.onNext,
  });

  final TourStepDef step;
  final int index;
  final int total;
  final VoidCallback onSkip;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleStyle = (theme.textTheme.titleMedium ?? const TextStyle())
        .copyWith(fontWeight: FontWeight.bold, color: scheme.onSurface);
    final bodyStyle = (theme.textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: scheme.onSurface);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: scheme.surface,
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: DefaultTextStyle(
          style: bodyStyle,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(step.titleAr, style: titleStyle),
                        const SizedBox(height: 6),
                        Text(step.bodyAr, style: bodyStyle),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    TextButton(
                      onPressed: onSkip,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('تخطي'),
                    ),
                    if (index > 0)
                      TextButton(
                        onPressed: onPrevious,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        child: const Text('السابق'),
                      ),
                    FilledButton(
                      onPressed: onNext,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(index == total - 1 ? 'إنهاء' : 'التالي'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResolvedStep {
  const _ResolvedStep({required this.step, required this.key});

  final TourStepDef step;
  final GlobalKey key;
}
