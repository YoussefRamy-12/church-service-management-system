import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import '../../auth/presentation/auth_providers.dart';
import 'tour_step.dart';
import 'tours/class_servant_tour.dart';

const onboardingSeenClassServantV1Key = 'onboarding_seen_class_servant_v1';

final onboardingSeenTrackingProvider = Provider<OnboardingSeenTracking>(
  (ref) => OnboardingSeenTracking(),
);

final onboardingTourControllerProvider = Provider<OnboardingTourController>(
  (ref) => OnboardingTourController(ref),
);

/// Local-only completion tracking. No backend or sync integration.
class OnboardingSeenTracking {
  Future<bool> hasSeen(String key) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key) ?? false;
  }

  Future<void> markSeen(String key) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, true);
  }
}

List<TourStep> tourStepsForRole(String? role, {required bool isMobile}) {
  if (role != ClassServantTour.role) return const [];
  return isMobile
      ? ClassServantTour.mobileSteps()
      : ClassServantTour.desktopSteps();
}

bool shouldStartClassServantTour({
  required String? role,
  required bool hasSeen,
}) =>
    role == ClassServantTour.role && !hasSeen;

class OnboardingTourController {
  OnboardingTourController(this._ref);

  final Ref _ref;

  Future<void> startForCurrentRole(
    BuildContext context, {
    required bool isMobile,
  }) async {
    final profile = await _ref.read(currentServantProfileProvider.future);
    final tracking = _ref.read(onboardingSeenTrackingProvider);
    final hasSeen = await tracking.hasSeen(onboardingSeenClassServantV1Key);
    if (!context.mounted ||
        !shouldStartClassServantTour(role: profile?.role, hasSeen: hasSeen)) {
      return;
    }

    final steps = tourStepsForRole(profile?.role, isMobile: isMobile)
        .where((step) => step.targetKey.currentContext != null)
        .toList(growable: false);
    if (steps.isEmpty) return;

    Future<void> markSeen() =>
        tracking.markSeen(onboardingSeenClassServantV1Key);

    late final TutorialCoachMark coachMark;
    coachMark = TutorialCoachMark(
      targets: [
        for (var index = 0; index < steps.length; index++)
          TargetFocus(
            identify: steps[index].id,
            keyTarget: steps[index].targetKey,
            enableOverlayTab: false,
            enableTargetTab: false,
            contents: [
              TargetContent(
                align: ContentAlign.bottom,
                child: _TourStepContent(
                  step: steps[index],
                  index: index,
                  total: steps.length,
                  onBack: index == 0 ? null : coachMarkPrevious,
                  onNext: () {
                    if (index == steps.length - 1) {
                      coachMark.finish();
                    } else {
                      coachMark.next();
                    }
                  },
                  onSkip: coachMarkSkip,
                ),
              ),
            ],
          ),
      ],
      colorShadow: Theme.of(context).colorScheme.scrim,
      opacityShadow: 0.78,
      pulseEnable: false,
      useSafeArea: true,
      hideSkip: true,
      beforeFocus: (target) async {
        final step = steps.firstWhere((item) => item.id == target.identify);
        final targetContext = step.targetKey.currentContext;
        if (targetContext == null) return;
        try {
          await Scrollable.ensureVisible(
            targetContext,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeInOut,
            alignment: 0.28,
          );
        } catch (_) {
          // A target may not belong to a Scrollable; keep the tour usable.
        }
      },
      onSkip: () {
        unawaited(markSeen());
        return true;
      },
      onFinish: () => unawaited(markSeen()),
    );

    void coachMarkPrevious() => coachMark.previous();
    void coachMarkSkip() => coachMark.skip();

    if (!context.mounted) return;
    coachMark.show(context: context);
  }
}

class _TourStepContent extends StatelessWidget {
  const _TourStepContent({
    required this.step,
    required this.index,
    required this.total,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
  });

  final TourStep step;
  final int index;
  final int total;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: scheme.surface,
        elevation: 8,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'الخطوة ${index + 1} من $total',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  step.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  step.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    TextButton(
                      onPressed: onSkip,
                      child: const Text('تخطي'),
                    ),
                    const Spacer(),
                    if (onBack != null)
                      TextButton(
                        onPressed: onBack,
                        child: const Text('السابق'),
                      ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: onNext,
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
