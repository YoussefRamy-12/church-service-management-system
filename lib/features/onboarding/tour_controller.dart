import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import '../auth/presentation/auth_providers.dart';
import '../auth/domain/servant_role_normalization.dart';
import 'tour_step.dart';
import 'seen_tracking.dart';
import 'tours/class_servant_tour.dart';
import 'tours/class_leader_tour.dart';
import 'tours/overall_leader_tour.dart';
import 'tours/overall_helper_tour.dart';
import 'tours/stage_leader_tour.dart';

final onboardingTourControllerProvider =
    Provider<OnboardingTourController>((ref) => OnboardingTourController(ref));

bool hasOnboardingTourForRole(String role) => const {
  ClassServantTour.role,
  ClassLeaderTour.role,
  OverallLeaderTour.role,
  OverallHelperTour.role,
  StageLeaderTour.role,
}.contains(normalizeServantRole(role));

List<TourStep> tourStepsForRole(String? role, {required bool isMobile}) {
  final canonicalRole = role == null ? null : normalizeServantRole(role);
  return switch (canonicalRole) {
    ClassLeaderTour.role => isMobile
        ? ClassLeaderTour.mobileSteps()
        : ClassLeaderTour.desktopSteps(),
    ClassServantTour.role => isMobile
        ? ClassServantTour.mobileSteps()
        : ClassServantTour.desktopSteps(),
    OverallLeaderTour.role => isMobile
        ? OverallLeaderTour.mobileSteps()
        : OverallLeaderTour.desktopSteps(),
    OverallHelperTour.role => isMobile
        ? OverallHelperTour.mobileSteps()
        : OverallHelperTour.desktopSteps(),
    StageLeaderTour.role => isMobile
        ? StageLeaderTour.mobileSteps()
        : StageLeaderTour.desktopSteps(),
    _ => const [],
  };
}

bool shouldStartTourForRole({
  required String? role,
  required bool hasSeen,
}) =>
    role != null && hasOnboardingTourForRole(role) && !hasSeen;

/// Kept for existing class-servant callers and tests.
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
    final role = profile == null ? null : normalizeServantRole(profile.role);
    if (role == null || !hasOnboardingTourForRole(role)) return;
    final tracking = _ref.read(onboardingSeenTrackingProvider);
    final seenKey = onboardingSeenKeyForRole(role);
    final hasSeen = await tracking.hasSeen(seenKey);
    if (!context.mounted ||
        !shouldStartTourForRole(role: role, hasSeen: hasSeen)) {
      return;
    }
    await _showTour(context, role: role, isMobile: isMobile, seenKey: seenKey);
  }

  Future<String?> clearSeenForCurrentRole() async {
    final profile = await _ref.read(currentServantProfileProvider.future);
    final role = profile == null ? null : normalizeServantRole(profile.role);
    if (role == null || !hasOnboardingTourForRole(role)) return null;
    await _ref
        .read(onboardingSeenTrackingProvider)
        .clearSeen(onboardingSeenKeyForRole(role));
    return role;
  }

  Future<void> replayForCurrentRole(
    BuildContext context, {
    required bool isMobile,
  }) async {
    final role = await clearSeenForCurrentRole();
    if (role == null || !context.mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!context.mounted) return;
    await startForCurrentRole(context, isMobile: isMobile);
  }

  Future<void> _showTour(
    BuildContext context, {
    required String role,
    required bool isMobile,
    required String seenKey,
  }) async {
    final tracking = _ref.read(onboardingSeenTrackingProvider);
    final steps = tourStepsForRole(role, isMobile: isMobile)
        .where((step) => step.targetKey.currentContext != null)
        .toList(growable: false);
    if (steps.isEmpty) return;

    Future<void> markSeen() => tracking.markSeen(seenKey);

    final coachMark = TutorialCoachMark(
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
                builder: (contentContext, controller) => _TourStepContent(
                  step: steps[index],
                  index: index,
                  total: steps.length,
                  onBack: index == 0 ? null : controller.previous,
                  onNext: controller.next,
                  onSkip: controller.skip,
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
