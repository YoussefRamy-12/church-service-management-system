import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/servant_role_normalization.dart';
import '../../../core/features/service_feature.dart';
import '../../../core/features/service_features_provider.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../auth/domain/entities/session_identity.dart';
import '../../auth/domain/entities/servant_profile.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../students/data/supabase_student_repository.dart';
import '../../students/domain/entities/student.dart';
import '../data/supabase_manual_bonus_repository.dart';
import '../domain/manual_bonus_models.dart';
import '../domain/manual_bonus_repository.dart';

final manualBonusRepositoryProvider = Provider<ManualBonusRepository>((ref) {
  return SupabaseManualBonusRepository(ref.watch(supabaseClientProvider));
});

final manualBonusSettingsProvider =
    FutureProvider.family<ManualBonusSettings, String>((ref, serviceId) {
  return ref.watch(manualBonusRepositoryProvider).getSettings(serviceId);
});

final manualBonusStudentsProvider =
    FutureProvider.family<List<Student>, String>((ref, serviceId) {
  return SupabaseStudentRepository(
    ref.watch(supabaseClientProvider),
  ).fetchStudentsForService(serviceId);
});

final manualBonusHistoryProvider = FutureProvider.family<
    ManualBonusHistory, ({String serviceId, String studentId})>((ref, key) {
  return ref.watch(manualBonusRepositoryProvider).getHistory(
        serviceId: key.serviceId,
        studentId: key.studentId,
      );
});

final manualBonusAccessProvider = FutureProvider.family<bool, String>(
  (ref, serviceId) async {
    final registry = ref.watch(serviceFeatureRegistryProvider);
    final flags = await ref.watch(serviceFeaturesProvider(serviceId).future);
    if (!flags.isEnabled('bonus_points', registry)) return false;

    final identity = await ref.watch(currentSessionIdentityProvider.future);
    if (identity is SuperAdminIdentity) return true;
    if (identity is! ServantIdentity && identity is! MultiServiceServantIdentity) {
      return false;
    }

    final settings = await ref.watch(
      manualBonusSettingsProvider(serviceId).future,
    );
    bool allowedProfile(ServantProfile profile) {
      if (!profile.isActive || profile.serviceId != serviceId) return false;
      final role = normalizeServantRole(profile.role);
      if (role == 'overall_leader' || role == 'overall_helper') return true;
      return settings.bonusRoles.contains(role);
    }

    return switch (identity) {
      ServantIdentity(:final profile) => allowedProfile(profile),
      MultiServiceServantIdentity(:final profiles) =>
        profiles.any(allowedProfile),
      _ => false,
    };
  },
);

bool manualBonusCanManage(String? role, {required bool isSuperAdmin}) =>
    isSuperAdmin || role == 'overall_leader' || role == 'overall_helper';
