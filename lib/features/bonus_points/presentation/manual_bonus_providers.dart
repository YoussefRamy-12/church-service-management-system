import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Reuses the existing get_service_student_directory RPC through the
/// feature repository; no Students feature or offline write pipeline is used.
final manualBonusStudentsProvider =
    FutureProvider.family<List<ManualBonusStudent>, String>((ref, serviceId) {
  return ref.watch(manualBonusRepositoryProvider).getStudents(serviceId);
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
    return ManualBonusAccess.disabled;
  }
  return ref.watch(manualBonusRepositoryProvider).getAccess(serviceId);
});
