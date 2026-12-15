import 'package:church_service_management_system/app/app_shell.dart';
import 'package:church_service_management_system/app/design/service_theme_scope.dart';
import 'package:church_service_management_system/app/theme.dart';
import 'package:church_service_management_system/core/database/app_database.dart';
import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/golden_test_helper.dart';
import 'tour_screen_catalog.dart';
import 'tour_validation_rules.dart';

/// Pumps the real screen for [entry], [role], and [config], starts its tour,
/// walks every step via the real Next/Finish buttons, and appends all
/// violations to [violations].
Future<void> validateScreenTourRun({
  required WidgetTester tester,
  required TourScreenEntry entry,
  required String role,
  required TourValidationConfig config,
  required List<TourViolation> violations,
  bool runEscapeChecks = false,
}) async {
  SharedPreferences.setMockInitialValues({});

  final db = AppDatabase.forTesting();
  final supabaseClient = createTourMockSupabaseClient();
  final tour = entry.resolveTour(role);
  final expectedSteps = tour.steps
      .where((s) => s.permissionPredicate?.call() ?? true)
      .toList();

  void addViolation(String stepId, String code, String detail) {
    violations.add(
      TourViolation(
        screen: entry.screenId,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: stepId,
        code: code,
        detail: detail,
      ),
    );
  }

  // V5: Step count rule (3..6 steps).
  if (expectedSteps.length < 3 || expectedSteps.length > 6) {
    addViolation(
      '*',
      'V5_STEP_COUNT',
      'Active steps count is ${expectedSteps.length} (expected 3..6)',
    );
  }

  // V1 static text checks on every step in the tour definition.
  for (final step in expectedSteps) {
    validateStaticStepText(
      screen: entry.screenId,
      role: role,
      config: config,
      tour: tour,
      step: step,
      out: violations,
    );
  }

  final capturedErrors = <FlutterErrorDetails>[];
  final FlutterExceptionHandler? prevOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    capturedErrors.add(details);
  };

  tester.view.physicalSize = config.viewport;
  tester.view.devicePixelRatio = 1.0;

  GoRouter? router;
  TourRuntime? runtime;

  try {
    final page = entry.buildPage(role);
    final routeWidget = entry.inAppShell
        ? page
        : (entry.selfHosted
            ? page
            : TourScreenHost(
                tour: tour,
                role: role,
                mode: entry.mode,
                requiredMountedTargets: entry.requiredMountedTargets,
                child: page,
              ));

    router = GoRouter(
      initialLocation: entry.routePath,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(),
          routes: [
            if (entry.inAppShell)
              ShellRoute(
                builder: (context, state, child) => ServiceThemeScope(
                  child: AppShell(serviceId: goldenServiceId, child: child),
                ),
                routes: [
                  GoRoute(
                    path: entry.routePath.substring(1),
                    builder: (context, state) => routeWidget,
                  ),
                  GoRoute(
                    path: 'service/$goldenServiceId/help',
                    builder: (context, state) => const Scaffold(),
                  ),
                  GoRoute(
                    path: 'sync',
                    builder: (context, state) => const Scaffold(),
                  ),
                ],
              )
            else
              GoRoute(
                path: entry.routePath.substring(1),
                builder: (context, state) => routeWidget,
              ),
          ],
        ),
      ],
    );

    final overrides = [
      ...buildBaseTourOverrides(
        role: role,
        db: db,
        supabaseClient: supabaseClient,
      ),
      if (entry.extraOverrides != null)
        ...entry.extraOverrides!(role, supabaseClient),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildAppTheme(),
          darkTheme: buildAppDarkTheme(),
          themeMode: config.brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          routerConfig: router,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(config.textScale),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: TourRoleScope(
                  role: role,
                  child: TourRuntimeScope(
                    child: Builder(
                      key: const Key('tour_runtime_probe'),
                      builder: (rtCtx) {
                        runtime = TourRuntimeScope.maybeOf(rtCtx) ?? runtime;
                        return child ?? const SizedBox.shrink();
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    // Wait for SharedPreferences + async providers + initial page render.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      runtime ??= _findTourRuntime(tester);
    }

    if (runtime == null) {
      _drainFlutterErrors(
        capturedErrors,
        entry.screenId,
        role,
        config,
        '*',
        violations,
      );
      addViolation('*', 'V7_TOUR_NEVER_STARTED', 'TourRuntime failed to initialize');
      return;
    }

    // Wait for automatic tour start or prompt button.
    if (entry.mode == TourLaunchMode.automatic) {
      for (var i = 0; i < 20; i++) {
        if (runtime!.runner.isRunning) break;
        await tester.pump(const Duration(milliseconds: 100));
      }
    } else {
      for (var i = 0; i < 20; i++) {
        if (find.text('ابدأ جولة سريعة').evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (find.text('ابدأ جولة سريعة').evaluate().isNotEmpty) {
        await tester.tap(find.text('ابدأ جولة سريعة'));
        await _pumpFrames(tester, count: 6, step: const Duration(milliseconds: 80));
      }
    }

    // If auto-start or prompt didn't start, force replay to probe whether ANY targets exist.
    if (!runtime!.runner.isRunning) {
      addViolation(
        '*',
        'V7_TOUR_NEVER_STARTED',
        entry.mode == TourLaunchMode.automatic
            ? 'Automatic tour did not start after screen loaded'
            : 'Prompt "ابدأ جولة سريعة" did not appear or failed to start tour',
      );
      await runtime!.replayCurrentScreen();
      await _pumpFrames(tester, count: 6, step: const Duration(milliseconds: 80));
    }

    if (!runtime!.runner.isRunning) {
      final registries = _collectRegistries(tester);
      for (final step in expectedSteps) {
        if (!_isMountedInAny(registries, step.targetId)) {
          addViolation(
            step.targetId,
            'V5_DEAD_STEP',
            'Target "${step.targetId}" never mounted for role $role',
          );
        }
      }
      _drainFlutterErrors(capturedErrors, entry.screenId, role, config, '*', violations);
      return;
    }

    // V7: Seen flag must be persisted immediately at start.
    if (!runtime!.preferences.isSeen(entry.screenId, role)) {
      addViolation(
        '*',
        'V7_SEEN_NOT_SET_AT_START',
        'Seen flag was not persisted when tour started',
      );
    }

    // Wait for first tooltip to appear.
    await _pumpUntilTooltipVisible(tester);

    final registries = _collectRegistries(tester);
    var lastMatchedIndex = -1;
    var guardIterations = 0;
    final maxIterations = expectedSteps.length + 3;

    while (runtime!.runner.isRunning && guardIterations < maxIterations) {
      guardIterations++;
      final stepIdx = _matchCurrentStepIndex(
        expectedSteps,
        startFrom: lastMatchedIndex + 1,
      );

      final TourStepDef currentStep;
      if (stepIdx != null) {
        for (var skipped = lastMatchedIndex + 1; skipped < stepIdx; skipped++) {
          addViolation(
            expectedSteps[skipped].targetId,
            'V5_DEAD_STEP',
            'Step "${expectedSteps[skipped].targetId}" was silently skipped',
          );
        }
        lastMatchedIndex = stepIdx;
        currentStep = expectedSteps[stepIdx];
      } else {
        final fallbackIdx =
            (lastMatchedIndex + 1).clamp(0, expectedSteps.length - 1);
        lastMatchedIndex = fallbackIdx;
        currentStep = expectedSteps[fallbackIdx];
      }

      final renderedIndex = guardIterations - 1;
      final isActualLastRendered = find.text('إنهاء').evaluate().isNotEmpty &&
          find.text('التالي').evaluate().isEmpty;

      // V1: Rendered text & contrast.
      validateRenderedStepText(
        tester: tester,
        screen: entry.screenId,
        role: role,
        config: config,
        step: currentStep,
        out: violations,
      );

      // V2: Controls check (use expectedSteps remaining count or actual rendered last check).
      final assumedTotal = isActualLastRendered
          ? renderedIndex + 1
          : expectedSteps.length;
      validateStepControls(
        tester: tester,
        screen: entry.screenId,
        role: role,
        config: config,
        step: currentStep,
        stepIndex: renderedIndex,
        totalSteps: assumedTotal,
        out: violations,
      );

      final targetKey = _findKeyInRegistries(registries, currentStep.targetId);

      // V3: Tooltip geometry.
      validateTooltipGeometry(
        tester: tester,
        screen: entry.screenId,
        role: role,
        config: config,
        step: currentStep,
        targetKey: targetKey,
        out: violations,
      );

      // V4: Target highlight specificity, visibility, kind, label.
      validateTargetHighlight(
        tester: tester,
        screen: entry.screenId,
        role: role,
        config: config,
        step: currentStep,
        targetKey: targetKey,
        out: violations,
      );

      _drainFlutterErrors(
        capturedErrors,
        entry.screenId,
        role,
        config,
        currentStep.targetId,
        violations,
      );

      // Advance via real Next or Finish button.
      final finishFinder = find.text('إنهاء');
      final nextFinder = find.text('التالي');
      if (nextFinder.evaluate().isNotEmpty &&
          nextFinder.last.hitTestable().evaluate().isNotEmpty) {
        final beforeTitle = currentStep.titleAr;
        await tester.tap(nextFinder.last);
        await _pumpFrames(
          tester,
          count: 10,
          step: const Duration(milliseconds: 90),
        );
        if (runtime!.runner.isRunning) {
          await _pumpUntilTooltipVisible(tester);
          final nextMatched = _matchCurrentStepIndex(
            expectedSteps,
            startFrom: lastMatchedIndex + 1,
          );
          if (nextMatched == null &&
              find.text(beforeTitle).evaluate().isNotEmpty) {
            addViolation(
              currentStep.targetId,
              'V2_NEXT_ADVANCE',
              'Tapping Next did not advance from "${currentStep.targetId}"',
            );
            break;
          }
        }
      } else if (finishFinder.evaluate().isNotEmpty &&
          finishFinder.last.hitTestable().evaluate().isNotEmpty) {
        await tester.tap(finishFinder.last);
        await _pumpFrames(
          tester,
          count: 10,
          step: const Duration(milliseconds: 90),
        );
        if (runtime!.runner.isRunning) {
          addViolation(
            currentStep.targetId,
            'V2_FINISH_END',
            'Tapping Finish did not end the tour',
          );
        }
        break;
      } else {
        // Neither Next nor Finish is hit-testable; end loop to avoid hanging.
        break;
      }
    }

    // Any trailing steps in expectedSteps that were never reached were silently skipped.
    for (var trailing = lastMatchedIndex + 1;
        trailing < expectedSteps.length;
        trailing++) {
      addViolation(
        expectedSteps[trailing].targetId,
        'V5_DEAD_STEP',
        'Step "${expectedSteps[trailing].targetId}" was silently skipped',
      );
    }

    if (runtime!.runner.isRunning) {
      runtime!.runner.cancelAll();
      await _pumpFrames(tester, count: 6, step: const Duration(milliseconds: 80));
    }

    // V7: Wait past cooldown (900ms) and ensure tour does not auto-restart.
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 100));
    if (runtime!.runner.isRunning) {
      addViolation(
        '*',
        'V7_TOUR_RESTARTED',
        'Tour restarted automatically after finishing',
      );
      runtime!.runner.cancelAll();
      await _pumpFrames(tester, count: 4, step: const Duration(milliseconds: 50));
    }

    // V7: Skip button, Esc key, and system Back checks (on primary config).
    if (runEscapeChecks && expectedSteps.isNotEmpty) {
      await _verifyEscapeMechanism(
        tester: tester,
        runtime: runtime!,
        label: 'Skip button',
        action: () async {
          final skip = find.text('تخطي الجولة');
          if (skip.evaluate().isNotEmpty &&
              skip.first.hitTestable().evaluate().isNotEmpty) {
            await tester.tap(skip.first);
          }
        },
        onFail: (detail) => addViolation('*', 'V7_ESCAPE_SKIP', detail),
      );

      await _verifyEscapeMechanism(
        tester: tester,
        runtime: runtime!,
        label: 'Esc key',
        action: () async {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        },
        onFail: (detail) => addViolation('*', 'V7_ESCAPE_ESC', detail),
      );

      await _verifyEscapeMechanism(
        tester: tester,
        runtime: runtime!,
        label: 'System Back',
        action: () async {
          await tester.binding.handlePopRoute();
          await _pumpFrames(
            tester,
            count: 4,
            step: const Duration(milliseconds: 50),
          );
          if (router!.routerDelegate.currentConfiguration.uri.path !=
              entry.routePath) {
            addViolation(
              '*',
              'V7_ESCAPE_BACK',
              'System Back navigated away from ${entry.routePath} instead of only closing tour',
            );
          }
        },
        onFail: (detail) => addViolation('*', 'V7_ESCAPE_BACK', detail),
      );
    }

    _drainFlutterErrors(
      capturedErrors,
      entry.screenId,
      role,
      config,
      '*',
      violations,
    );
  } finally {
    // Unmount widget tree and pump enough to flush any 120ms target-wait timers.
    FlutterError.onError = prevOnError;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    router?.dispose();
    supabaseClient.dispose();
    await db.close();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }
}

Future<void> _verifyEscapeMechanism({
  required WidgetTester tester,
  required TourRuntime runtime,
  required String label,
  required Future<void> Function() action,
  required void Function(String detail) onFail,
}) async {
  final replayed = await runtime.replayCurrentScreen();
  await _pumpFrames(tester, count: 8, step: const Duration(milliseconds: 80));
  if (!replayed || !runtime.runner.isRunning) {
    onFail('Could not replay tour to verify $label');
    return;
  }
  await _pumpUntilTooltipVisible(tester);
  await action();
  await _pumpFrames(tester, count: 8, step: const Duration(milliseconds: 80));
  if (runtime.runner.isRunning) {
    onFail('$label failed to end the active tour');
    runtime.runner.cancelAll();
    await _pumpFrames(tester, count: 4, step: const Duration(milliseconds: 50));
  }
}

Future<void> _pumpFrames(
  WidgetTester tester, {
  required int count,
  required Duration step,
}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(step);
  }
}

Future<void> _pumpUntilTooltipVisible(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    if (find.text('التالي').evaluate().isNotEmpty ||
        find.text('إنهاء').evaluate().isNotEmpty) {
      // Wait for focus animation + AnimatedOpacity fade-in to finish so
      // AnimatedFocusLight._isAnimating becomes false before tapping Next.
      await _pumpFrames(tester, count: 4, step: const Duration(milliseconds: 90));
      return;
    }
    await tester.pump(const Duration(milliseconds: 80));
  }
}

int? _matchCurrentStepIndex(
  List<TourStepDef> expectedSteps, {
  required int startFrom,
}) {
  final tooltip = findActiveTooltipMaterial();
  if (tooltip.evaluate().isEmpty) return null;
  for (var i = startFrom; i < expectedSteps.length; i++) {
    final step = expectedSteps[i];
    if (find.descendant(of: tooltip, matching: find.text(step.titleAr)).evaluate().isNotEmpty &&
        find.descendant(of: tooltip, matching: find.text(step.bodyAr)).evaluate().isNotEmpty) {
      return i;
    }
  }
  for (var i = 0; i < expectedSteps.length; i++) {
    final step = expectedSteps[i];
    if (find.descendant(of: tooltip, matching: find.text(step.titleAr)).evaluate().isNotEmpty) {
      return i;
    }
  }
  return null;
}

TourRuntime? _findTourRuntime(WidgetTester tester) {
  final probe = find.byKey(const Key('tour_runtime_probe')).evaluate();
  for (final el in probe) {
    final rt = TourRuntimeScope.maybeOf(el);
    if (rt != null) return rt;
  }
  return null;
}

List<TourRegistry> _collectRegistries(WidgetTester tester) {
  final registries = <TourRegistry>[];
  for (final el in find.byType(TourRegistryScope).evaluate()) {
    el.visitChildren((child) {
      final reg = TourRegistryScope.maybeOf(child);
      if (reg != null) registries.add(reg);
    });
  }
  return registries;
}

bool _isMountedInAny(List<TourRegistry> registries, String targetId) {
  for (final reg in registries) {
    if (reg.isMounted(targetId)) return true;
  }
  return false;
}

GlobalKey? _findKeyInRegistries(List<TourRegistry> registries, String targetId) {
  for (final reg in registries.reversed) {
    final key = reg.getKey(targetId);
    if (key?.currentContext != null) return key;
  }
  return null;
}

void _drainFlutterErrors(
  List<FlutterErrorDetails> errors,
  String screen,
  String role,
  TourValidationConfig config,
  String stepId,
  List<TourViolation> out,
) {
  if (errors.isEmpty) return;
  for (final details in errors) {
    final msg = details.exceptionAsString();
    final isOverflow = msg.contains('overflowed') || msg.contains('RenderFlex');
    out.add(
      TourViolation(
        screen: screen,
        role: role,
        viewport: config.viewportLabel,
        scale: config.scaleLabel,
        theme: config.themeLabel,
        stepId: stepId,
        code: isOverflow ? 'V3_TOOLTIP_OVERFLOW' : 'V3_LAYOUT_EXCEPTION',
        detail: msg.split('\n').first,
      ),
    );
  }
  errors.clear();
}
