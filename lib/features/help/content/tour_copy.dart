import 'tour_copy_model.dart';
import 'class_servant.dart';
import 'class_leader.dart';
import '../../../core/auth/servant_role_normalization.dart';
import '../../../app/ui/role_labels.dart';
import 'overall_helper.dart';
import 'overall_leader.dart';
import 'stage_leader.dart';

HelpTourCopy helpTourCopyFor(String role,String id) {
  final canonicalRole = normalizeServantRole(role);
  final copy = switch(canonicalRole) {
'overall_leader' => overallLeaderTourCopy[id] ?? _fallback,
'overall_helper' => overallHelperTourCopy[id] ?? _fallback,
'stage_leader' => stageLeaderTourCopy[id] ?? _fallback,
'class_servant' => classServantTourCopy[id] ?? _fallback,
'class_leader' => classLeaderTourCopy[id] ?? _fallback,
_ => _fallback,
  };
  return HelpTourCopy(copy.title, '${copy.description} الدور: ${roleDisplayName(canonicalRole)}.');
}
const _fallback = HelpTourCopy('التعرّف على الشاشة','استخدم هذه الشاشة وفق نطاق الصلاحيات المرتبط بحسابك.');
