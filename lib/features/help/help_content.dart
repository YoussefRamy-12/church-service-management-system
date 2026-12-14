import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/auth/servant_role_normalization.dart';
import '../auth/presentation/auth_providers.dart';
import 'content/role_content.dart';
import 'content/shared.dart';

export 'content/shared.dart' show HelpFaq;
export 'content/help_feature_registry.dart';

List<HelpFaq> helpFaqsForRole(String? role) =>
    faqsForCanonicalRole(role == null ? null : normalizeServantRole(role));

final helpFaqs = faqsForCanonicalRole(null);

String normalizeHelpSearch(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ئ', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ة', 'ه')
    .toLowerCase()
    .trim();

final helpFaqsProvider = Provider<List<HelpFaq>>((ref) {
  if (!ref.exists(currentServantProfileProvider)) {
    return helpFaqsForRole(null);
  }
  final profile = ref.watch(currentServantProfileProvider).asData?.value;
  return helpFaqsForRole(profile?.role);
});
