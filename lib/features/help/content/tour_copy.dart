import 'tour_copy_model.dart';
import 'class_servant.dart';
import 'overall_helper.dart';
import 'overall_leader.dart';
import 'stage_leader.dart';

HelpTourCopy helpTourCopyFor(String role,String id) => switch(role) {
'overall_leader' => overallLeaderTourCopy[id] ?? _fallback,
'overall_helper' => overallHelperTourCopy[id] ?? _fallback,
'stage_leader' => stageLeaderTourCopy[id] ?? _fallback,
'class_servant' => classServantTourCopy[id] ?? _fallback,
_ => _fallback,
};
const _fallback = HelpTourCopy('التعرّف على الشاشة','استخدم هذه الشاشة وفق نطاق الصلاحيات المرتبط بحسابك.');
