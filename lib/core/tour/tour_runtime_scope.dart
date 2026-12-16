import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tour_models.dart';
import 'tour_preferences.dart';
import 'tour_runner.dart';

/// Owns the single app-wide tour runner and the current screen's replay target.
class TourRuntime {
  TourRuntime(SharedPreferences preferences)
      : preferences = TourPreferences(preferences),
        runner = TourRunner(preferences: TourPreferences(preferences));

  final TourPreferences preferences;
  final TourRunner runner;
  final List<_CurrentScreenTour> _screens = <_CurrentScreenTour>[];

  void registerScreen({
    required Object token,
    required BuildContext context,
    required ScreenTour tour,
    required String role,
    Future<void> Function()? onReplay,
  }) {
    final registration = _CurrentScreenTour(
      token: token,
      context: context,
      tour: tour,
      role: role,
      onReplay: onReplay,
    );
    final existingIndex =
        _screens.indexWhere((screen) => identical(screen.token, token));
    final current = _screens.isEmpty ? null : _screens.last;
    final previous =
        existingIndex >= 0 ? _screens[existingIndex] : null;
    final isCurrentRegistration =
        existingIndex >= 0 && existingIndex == _screens.length - 1;
    final screenChanged = existingIndex < 0 &&
        current != null &&
        (current.tour.screenId != tour.screenId || current.role != role);
    final registrationIdentityChanged = previous != null &&
        (previous.tour.screenId != tour.screenId || previous.role != role);
    final currentTargetsChanged = previous != null &&
        isCurrentRegistration &&
        !_sameTourTargets(previous.tour, tour);
    if (screenChanged || registrationIdentityChanged || currentTargetsChanged) {
      runner.cancelAll();
    }

    if (existingIndex >= 0) {
      final existing = previous!;
      if (existing.tour.screenId != tour.screenId || existing.role != role) {
        _screens.removeAt(existingIndex);
        _screens.add(registration);
      } else {
        _screens[existingIndex] = registration;
      }
    } else {
      _screens.add(registration);
    }
  }

  void unregisterScreen(Object token) {
    final wasCurrent = _screens.isNotEmpty &&
        identical(_screens.last.token, token);
    _screens.removeWhere((screen) => identical(screen.token, token));
    if (wasCurrent) runner.cancelAll();
  }

  Future<void> start(
    BuildContext context,
    ScreenTour tour, {
    required String role,
    bool forceReplay = false,
  }) =>
      runner.enqueue(context, tour, role: role, forceReplay: forceReplay);

  /// Replays the top-most currently mounted screen's tour.
  Future<bool> replayCurrentScreen() async {
    while (_screens.isNotEmpty) {
      final current = _screens.last;
      if (!current.context.mounted) {
        _screens.removeLast();
        continue;
      }
      if (current.onReplay != null) {
        await current.onReplay!();
      } else {
        await runner.enqueue(
          current.context,
          current.tour,
          role: current.role,
          forceReplay: true,
        );
      }
      return true;
    }
    return false;
  }

  void dispose() {
    runner.dispose();
    _screens.clear();
  }
}

bool _sameTourTargets(ScreenTour left, ScreenTour right) {
  if (left.steps.length != right.steps.length) return false;
  for (var index = 0; index < left.steps.length; index++) {
    if (left.steps[index].targetId != right.steps[index].targetId) {
      return false;
    }
  }
  return true;
}

class _CurrentScreenTour {
  const _CurrentScreenTour({
    required this.token,
    required this.context,
    required this.tour,
    required this.role,
    this.onReplay,
  });

  final Object token;
  final BuildContext context;
  final ScreenTour tour;
  final String role;
  final Future<void> Function()? onReplay;
}

/// Shares the authenticated user's normalized role with nested pushed pages.
class TourRoleScope extends InheritedWidget {
  const TourRoleScope({super.key, required this.role, required super.child});

  final String role;

  static String? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<TourRoleScope>()
      ?.role;

  @override
  bool updateShouldNotify(TourRoleScope oldWidget) => role != oldWidget.role;
}

/// Provides one [TourRuntime] for the entire routed application.
class TourRuntimeScope extends StatefulWidget {
  const TourRuntimeScope({super.key, required this.child});

  final Widget child;

  static TourRuntime? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_TourRuntimeInherited>()
      ?.runtime;

  static bool isPresent(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_TourRuntimeInherited>() != null;

  @override
  State<TourRuntimeScope> createState() => _TourRuntimeScopeState();
}

class _TourRuntimeScopeState extends State<TourRuntimeScope> {
  late final Future<TourRuntime> _runtimeFuture =
      SharedPreferences.getInstance().then((preferences) async {
    final runtime = TourRuntime(preferences);
    await runtime.preferences.migrateLegacyKeys();
    return runtime;
  });

  @override
  void dispose() {
    _runtimeFuture.then((runtime) => runtime.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TourRuntime>(
      future: _runtimeFuture,
      builder: (context, snapshot) => _TourRuntimeInherited(
        runtime: snapshot.data,
        child: widget.child,
      ),
    );
  }
}

class _TourRuntimeInherited extends InheritedWidget {
  const _TourRuntimeInherited({
    required this.runtime,
    required super.child,
  });

  final TourRuntime? runtime;

  @override
  bool updateShouldNotify(_TourRuntimeInherited oldWidget) =>
      runtime != oldWidget.runtime;
}
