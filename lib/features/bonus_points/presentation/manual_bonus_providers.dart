import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/servant_role_normalization.dart';
import '../../../core/features/service_feature.dart';
import '../../../core/features/service_features_provider.dart';
import '../../../core/network/supabase_client_provider.dart';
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

/// Reuses the existing get_service_student_directory RPC without depending on
/// the Students feature's repository or its offline-first write pipeline.
final manualBonusStudentsProvider =
    FutureProvider.family<List<ManualBonusStudent>, String>((ref, serviceId) async {
  final rows = await ref.watch(supabaseClientProvider).rpc(
    'get_service_student_directory',
    params: {'p_service_id': serviceId},
  );
  return (rows as List)
      .map(
        (row) => ManualBonusStudent.fromDirectoryRow(
          Map<String, dynamic>.from(row as Map),
        ),
      )
      .toList(growable: false);
});

final manualBonusHistoryProvider = FutureProvider.family<
    ManualBonusHistory, ({String serviceId, String studentId})>((ref, key) {
  return ref.watch(manualBonusRepositoryProvider).getHistory(
        serviceId: key.serviceId,
        studentId: key.studentId,
      );
});

final manualBonusAccessProvider =
    FutureProvider.family<ManualBonusAccess, String>((ref, serviceId) async {
  final registry = ref.watch(serviceFeatureRegistryProvider);
  final flags = await ref.watch(serviceFeaturesProvider(serviceId).future);
  if (!flags.isEnabled('bonus_points', registry)) {
    return ManualBonusAccess.denied;
  }

  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return ManualBonusAccess.denied;

  final admin = await client
      .from('system_administrators')
      .select('status')
      .eq('auth_user_id', userId)
      .maybeSingle();
  if (admin?['status'] == 'active') {
    return const ManualBonusAccess(
      isSuperAdmin: true,
      isAllowedRole: true,
    );
  }

  final profile = await client
      .from('servant_profiles')
      .select('role, account_status')
      .eq('auth_user_id', userId)
      .eq('service_id', serviceId)
      .maybeSingle();
  if (profile == null || profile['account_status'] != 'active') {
    return ManualBonusAccess.denied;
  }

  final role = normalizeServantRole(profile['role'] as String?);
  final settings = await ref.watch(manualBonusSettingsProvider(serviceId).future);
  return ManualBonusAccess(
    role: role,
    isAllowedRole: settings.bonusRoles.contains(role),
  );
});
