import 'shared.dart';
import 'class_servant.dart';
import 'class_leader.dart';
import '../../../app/ui/role_labels.dart';
import 'overall_helper.dart';
import 'overall_leader.dart';
import 'stage_leader.dart';
const _overallLeaderDashboardFaq = HelpFaq(id:'ol-class-dashboard',featureId:'class_dashboard',category:'لوحة الخدمة',question:'كيف أراجع لوحة الفصل؟',answer:'من لوحة المرحلة افتح الفصل المطلوب لمراجعة ملخصه والتلاميذ المرتبطين به. استخدم لوحة الفصل لمراجعة البيانات، ثم انتقل إلى الشاشة المتخصصة لتنفيذ الإجراءات المتاحة.');
const _overallHelperDashboardFaq = HelpFaq(id:'oh-class-dashboard',featureId:'class_dashboard',category:'لوحة الخدمة',question:'كيف أراجع لوحة الفصل؟',answer:'من لوحة المرحلة افتح الفصل المطلوب لمراجعة ملخصه والتلاميذ المرتبطين به. تقتصر الإجراءات على ما تسمح به صلاحيات دورك.');
const roleFaqs = <String,List<HelpFaq>>{'overall_leader':[...overallLeaderFaqs,_overallLeaderDashboardFaq],'overall_helper':[...overallHelperFaqs,_overallHelperDashboardFaq],'stage_leader':stageLeaderFaqs,'class_servant':classServantFaqs,'class_leader':classLeaderFaqs};
List<HelpFaq> faqsForCanonicalRole(String? role) => [
  ...sharedHelpFaqs,
  if (role != null) HelpFaq(
    id: 'shared-role-name',
    featureId: 'account_settings',
    category: 'الحساب والإعدادات',
    question: 'ما اسم الدور المرتبط بحسابي؟',
    answer: 'الدور المسجل لحسابك هو «${roleDisplayName(role)}». تحدد صلاحيات هذا الدور الشاشات والإجراءات المتاحة لك.',
  ),
  ...?roleFaqs[role],
];
