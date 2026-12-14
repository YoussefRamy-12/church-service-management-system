import '../../features/auth/domain/servant_role_normalization.dart';

/// The canonical Arabic display name for each servant role.
/// Keep this as the single source used by account and servant screens,
/// Help Center content, and onboarding tours.
String roleDisplayName(String? role) => switch (normalizeServantRole(role)) {
  'system_admin' => 'مسؤول النظام',
  'overall_leader' => 'أمين الخدمة',
  'overall_helper' => 'مساعد أمين الخدمة',
  'stage_leader' => 'أمين المرحلة',
  'class_leader' => 'أمين الفصل',
  'class_servant' => 'خادم الفصل',
  _ => role ?? 'مستخدم',
};

/// Backwards-compatible name used by existing account and servant screens.
String formatRoleLabel(String? role) => roleDisplayName(role);
