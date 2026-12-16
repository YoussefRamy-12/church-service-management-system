import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'tour_models.dart';
import 'tour_registry.dart';
import 'tour_runtime_scope.dart';

enum TourLaunchMode { automatic, prompt }

/// Adds the per-screen registry and its automatic or first-visit prompt launch.
class TourScreenHost extends StatelessWidget {
  const TourScreenHost({
    super.key,
    required this.child,
    required this.tour,
    this.role,
    required this.mode,
    this.ready = true,
    this.requiredMountedTargets = 1,
    this.showHelpMenu = true,
  });

  final Widget child;
  final ScreenTour? tour;
  final String? role;
  final TourLaunchMode mode;
  final bool ready;
  final int requiredMountedTargets;
  final bool showHelpMenu;

  @override
  Widget build(BuildContext context) {
    return TourRegistryScope(
      child: _TourScreenLaunchLayer(
          tour: tour,
        role: role ?? TourRoleScope.maybeOf(context) ?? 'authenticated',
        mode: mode,
        ready: ready,
        requiredMountedTargets: requiredMountedTargets,
        showHelpMenu: showHelpMenu,
        child: child,
      ),
    );
  }
}

class _TourScreenLaunchLayer extends StatefulWidget {
  const _TourScreenLaunchLayer({
    required this.child,
    required this.tour,
    required this.role,
    required this.mode,
    required this.ready,
    required this.requiredMountedTargets,
    required this.showHelpMenu,
  });

  final Widget child;
  final ScreenTour? tour;
  final String role;
  final TourLaunchMode mode;
  final bool ready;
  final int requiredMountedTargets;
  final bool showHelpMenu;

  @override
  State<_TourScreenLaunchLayer> createState() =>
      _TourScreenLaunchLayerState();
}

class _TourScreenLaunchLayerState extends State<_TourScreenLaunchLayer> {
  final Object _registrationToken = Object();
  Timer? _retryTimer;
  bool _launchChecked = false;
  bool _promptVisible = false;
  int _targetWaitAttempts = 0;
  TourRuntime? _runtime;
  bool _registered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindRuntime();
  }

  @override
  void didUpdateWidget(covariant _TourScreenLaunchLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final screenChanged = oldWidget.tour?.screenId != widget.tour?.screenId;
    final launchConfigChanged = screenChanged ||
        oldWidget.role != widget.role ||
        oldWidget.mode != widget.mode ||
        oldWidget.ready != widget.ready ||
        oldWidget.requiredMountedTargets != widget.requiredMountedTargets;
    if (launchConfigChanged) {
      _launchChecked = false;
      _targetWaitAttempts = 0;
      _promptVisible = false;
      _retryTimer?.cancel();
    }
    if (launchConfigChanged || oldWidget.tour != widget.tour) {
      _bindRuntime();
    }
  }

  void _bindRuntime() {
    final runtime = TourRuntimeScope.maybeOf(context);
    if (!identical(runtime, _runtime)) {
      if (_registered) _runtime?.runner.cancelAll();
      _runtime?.unregisterScreen(_registrationToken);
      _runtime = runtime;
      _registered = false;
    }
    final tour = widget.tour;
    if (runtime == null ||
        tour == null ||
        (tour.rolePredicate != null && !tour.rolePredicate!(widget.role))) {
      if (_registered) runtime?.runner.cancelAll();
      _runtime?.unregisterScreen(_registrationToken);
      _registered = false;
      return;
    }
    runtime.registerScreen(
      token: _registrationToken,
      context: context,
      tour: tour,
      role: widget.role,
      onReplay: _replayCurrentScreen,
    );
    _registered = true;
    _scheduleLaunchCheck();
  }

  void _scheduleLaunchCheck() {
    if (!widget.ready || widget.tour == null || _launchChecked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkLaunch();
    });
  }

  Future<void> _checkLaunch() async {
    if (!mounted || _launchChecked || !widget.ready) return;
    final runtime = _runtime;
    final tour = widget.tour;
    if (runtime == null || tour == null) return;

    final registry = TourRegistryScope.maybeOf(context);
    final eligibleSteps = tour.steps
        .where((step) => step.permissionPredicate?.call() ?? true)
        .toList();
    final requiredCount = widget.mode == TourLaunchMode.automatic
        ? widget.requiredMountedTargets.clamp(0, eligibleSteps.length).toInt()
        : 1;
    final readyTargets = eligibleSteps.take(requiredCount).toList();
    final hasRequiredTargets = registry != null &&
        readyTargets.length == requiredCount &&
        readyTargets.every((step) => registry.isMounted(step.targetId));
    final hasAnyTarget = registry != null &&
        eligibleSteps.any((step) => registry.isMounted(step.targetId));
    final targetsReady = widget.mode == TourLaunchMode.automatic
        ? hasRequiredTargets
        : hasAnyTarget;
    if (!targetsReady) {
      if (_targetWaitAttempts++ >= 50) return;
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(milliseconds: 120), () {
        if (mounted) _checkLaunch();
      });
      return;
    }

    _launchChecked = true;
    if (widget.mode == TourLaunchMode.automatic) {
      if (runtime.preferences.autoToursEnabled &&
          !runtime.preferences.isSeen(tour.screenId, widget.role)) {
        await runtime.start(context, tour, role: widget.role);
      }
      return;
    }

    if (!runtime.preferences.isSeen(tour.screenId, widget.role) &&
        !runtime.preferences.isPromptDismissed(tour.screenId, widget.role)) {
      setState(() => _promptVisible = true);
    }
  }

  Future<void> _replayCurrentScreen() async {
    final runtime = _runtime;
    final tour = widget.tour;
    if (runtime == null || tour == null) return;
    if (_promptVisible && mounted) {
      setState(() => _promptVisible = false);
    }
    await runtime.start(
      context,
      tour,
      role: widget.role,
      forceReplay: true,
    );
  }

  Future<void> _startPromptTour() async {
    final runtime = _runtime;
    final tour = widget.tour;
    if (runtime == null || tour == null) return;
    setState(() => _promptVisible = false);
    await runtime.start(
      context,
      tour,
      role: widget.role,
      forceReplay: true,
    );
  }

  Future<void> _dismissPrompt() async {
    final runtime = _runtime;
    final tour = widget.tour;
    if (runtime != null && tour != null) {
      await runtime.preferences.markPromptDismissed(tour.screenId, widget.role);
    }
    if (mounted) setState(() => _promptVisible = false);
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    if (_registered) _runtime?.runner.cancelAll();
    _runtime?.unregisterScreen(_registrationToken);
    _registered = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (widget.showHelpMenu)
          PositionedDirectional(
            top: MediaQuery.paddingOf(context).top + kToolbarHeight + 6,
            end: 12,
            child: Material(
              elevation: 4,
              color: Theme.of(context).colorScheme.surface,
              shape: const CircleBorder(),
              child: PopupMenuButton<String>(
                tooltip: 'المساعدة',
                icon: const Icon(Icons.help_outline_rounded),
                onSelected: (value) async {
                  final runtime = TourRuntimeScope.maybeOf(context);
                  if (value == 'tour') {
                    await runtime?.replayCurrentScreen();
                  } else if (value == 'help') {
                    GoRouter.of(context).go('/help');
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'tour',
                    child: Text('جولة هذه الشاشة'),
                  ),
                  PopupMenuItem(
                    value: 'help',
                    child: Text('مركز المساعدة'),
                  ),
                ],
              ),
            ),
          ),
        if (_promptVisible)
          PositionedDirectional(
            top: MediaQuery.paddingOf(context).top + kToolbarHeight + 8,
            start: 12,
            end: 72,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Material(
                  elevation: 8,
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 4, 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: _startPromptTour,
                          child: const Text('ابدأ جولة سريعة'),
                        ),
                        IconButton(
                          tooltip: 'إخفاء',
                          visualDensity: VisualDensity.compact,
                          onPressed: _dismissPrompt,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
