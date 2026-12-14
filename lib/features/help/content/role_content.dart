import 'shared.dart';
import 'class_servant.dart';
import 'overall_helper.dart';
import 'overall_leader.dart';
import 'stage_leader.dart';
const _overallLeaderDashboardFaq = HelpFaq(id:'ol-class-dashboard',featureId:'class_dashboard',category:'لوحة الخدمة',question:'كيف أراجع لوحة الفصل؟',answer:'من لوحة المرحلة افتح الفصل المطلوب لمراجعة ملخصه والتلاميذ المرتبطين به. استخدم لوحة الفصل لمراجعة البيانات، ثم انتقل إلى الشاشة المتخصصة لتنفيذ الإجراءات المتاحة.');
const _overallHelperDashboardFaq = HelpFaq(id:'oh-class-dashboard',featureId:'class_dashboard',category:'لوحة الخدمة',question:'كيف أراجع لوحة الفصل؟',answer:'من لوحة المرحلة افتح الفصل المطلوب لمراجعة ملخصه والتلاميذ المرتبطين به. تقتصر الإجراءات على ما تسمح به صلاحيات دورك.');
const roleFaqs = <String,List<HelpFaq>>{'overall_leader':[...overallLeaderFaqs,_overallLeaderDashboardFaq],'overall_helper':[...overallHelperFaqs,_overallHelperDashboardFaq],'stage_leader':stageLeaderFaqs,'class_servant':classServantFaqs};
List<HelpFaq> faqsForCanonicalRole(String? role) => [...sharedHelpFaqs,...?roleFaqs[role]];
