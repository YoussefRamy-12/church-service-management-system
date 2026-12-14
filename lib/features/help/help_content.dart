import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/presentation/auth_providers.dart';

/// Placeholder FAQ content. Edit these local entries before production use.
/// Empty [roles] means the question is visible to every signed-in role.
class HelpFaq {
  const HelpFaq({
    required this.id,
    required this.category,
    required this.question,
    required this.answer,
    this.roles = const [],
  });

  final String id;
  final String category;
  final String question;
  final String answer;
  final List<String> roles;
}

/// All content is bundled with the app: no API, Supabase, or migration.
const helpFaqs = <HelpFaq>[
  HelpFaq(
    id: 'login',
    category: 'الحساب والدخول',
    question: 'كيف أسجّل الدخول إلى النظام؟',
    answer: 'هذه إجابة تجريبية قابلة للتعديل: أدخل البريد الإلكتروني وكلمة المرور المعتمدين لحسابك، ثم اضغط تسجيل الدخول.',
  ),
  HelpFaq(
    id: 'language',
    category: 'الحساب والدخول',
    question: 'كيف أغيّر لغة واجهة النظام؟',
    answer: 'هذه إجابة تجريبية قابلة للتعديل: إعداد اللغة الحالي هو العربية. ستُضاف خيارات تغيير اللغة عند اعتمادها.',
  ),
  HelpFaq(
    id: 'offline',
    category: 'الاتصال والمزامنة',
    question: 'هل يمكنني استخدام النظام دون إنترنت؟',
    answer: 'هذه إجابة تجريبية قابلة للتعديل: يمكنك استخدام البيانات المتاحة محليًا، وقد تتأخر بعض العمليات التي تحتاج إلى اتصال.',
  ),
  HelpFaq(
    id: 'sync',
    category: 'الاتصال والمزامنة',
    question: 'كيف تتم مزامنة البيانات بعد عودة الإنترنت؟',
    answer: 'هذه إجابة تجريبية قابلة للتعديل: يتولى النظام إرسال العمليات المحلية المعلّقة عند توفر الاتصال. راجع مركز المزامنة لمتابعة الحالة.',
  ),
  HelpFaq(
    id: 'switch-service',
    category: 'الحساب والدخول',
    question: 'كيف أنتقل إلى خدمة أخرى؟',
    answer: 'هذه إجابة تجريبية قابلة للتعديل: استخدم خيار تغيير الخدمة من القائمة إذا كان حسابك مرتبطًا بأكثر من خدمة.',
  ),

  // overall_leader — 8 placeholder FAQs
  HelpFaq(id: 'ol-dashboard', category: 'إدارة الخدمة', question: 'كيف أتابع ملخص الخدمة بالكامل؟', answer: 'إجابة تجريبية: افتح لوحة الخدمة لمراجعة المؤشرات والملخصات المتاحة.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-stages', category: 'إدارة الخدمة', question: 'كيف أضيف مرحلة جديدة؟', answer: 'إجابة تجريبية: افتح إعدادات الهيكل التنظيمي واتبع خطوات إضافة المرحلة.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-classes', category: 'إدارة الخدمة', question: 'كيف أنشئ فصلًا داخل مرحلة؟', answer: 'إجابة تجريبية: اختر المرحلة ثم أضف الفصل من شاشة إدارة الهيكل.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-servants', category: 'إدارة الخدام', question: 'كيف أراجع حسابات الخدام وطلباتهم؟', answer: 'إجابة تجريبية: افتح إدارة الخدام لمراجعة الحسابات والطلبات المتاحة.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-roles', category: 'إدارة الخدام', question: 'كيف أحدد صلاحيات الخادم؟', answer: 'إجابة تجريبية: اختر الخادم وراجع الدور المسند إليه قبل حفظ أي تعديل.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-reports', category: 'التقارير', question: 'كيف أراجع تقارير الخدمة؟', answer: 'إجابة تجريبية: افتح التقارير وحدد الفترة والمرحلة المطلوبة.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-export', category: 'التقارير', question: 'كيف أصدّر بيانات الخدمة؟', answer: 'إجابة تجريبية: استخدم شاشة تصدير البيانات وحدد نطاق التصدير المناسب.', roles: ['overall_leader']),
  HelpFaq(id: 'ol-branding', category: 'إعدادات الخدمة', question: 'كيف أعدّل شعار وألوان الخدمة؟', answer: 'إجابة تجريبية: افتح بيانات الخدمة وعدّل عناصر الهوية المتاحة لصلاحيتك.', roles: ['overall_leader']),

  // overall_helper — 8 placeholder FAQs
  HelpFaq(id: 'oh-dashboard', category: 'إدارة الخدمة', question: 'ما البيانات التي أجدها في لوحة الخدمة؟', answer: 'إجابة تجريبية: تعرض اللوحة ملخصات الخدمة والاختصارات المتاحة.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-students', category: 'التلاميذ', question: 'كيف أبحث عن تلميذ في جميع الفصول؟', answer: 'إجابة تجريبية: افتح صفحة التلاميذ واستخدم البحث أو عوامل التصفية.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-attendance', category: 'الحضور', question: 'كيف أراجع تسجيلات الحضور؟', answer: 'إجابة تجريبية: افتح الحضور واختر الاجتماع والفصل لمراجعة التسجيلات.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-followup', category: 'المتابعة', question: 'كيف أتابع الحالات التي تحتاج إلى متابعة؟', answer: 'إجابة تجريبية: افتح المتابعة وراجع الحالات المسندة أو المتاحة لك.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-reports', category: 'التقارير', question: 'كيف أقرأ تقرير الحضور؟', answer: 'إجابة تجريبية: حدد الفترة والمرحلة ثم راجع ملخص الحضور.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-prep', category: 'التحضير', question: 'كيف أراجع تحضيرات الخدام؟', answer: 'إجابة تجريبية: افتح صفحة التحضير واختر الاجتماع أو الخادم.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-notebook', category: 'النوتة الروحية', question: 'كيف أتابع النوتة الروحية للتلاميذ؟', answer: 'إجابة تجريبية: افتح النوتة الروحية وحدد الفصل أو التلميذ.', roles: ['overall_helper']),
  HelpFaq(id: 'oh-export', category: 'التقارير', question: 'متى أستخدم تصدير البيانات؟', answer: 'إجابة تجريبية: استخدم التصدير عند الحاجة إلى نسخة ملف من البيانات المسموح لك بها.', roles: ['overall_helper']),

  // stage_leader — 8 placeholder FAQs
  HelpFaq(id: 'sl-dashboard', category: 'إدارة المرحلة', question: 'كيف أفتح لوحة المرحلة الخاصة بي؟', answer: 'إجابة تجريبية: اختر المرحلة المرتبطة بحسابك من لوحة الخدمة.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-classes', category: 'إدارة المرحلة', question: 'كيف أراجع فصول المرحلة؟', answer: 'إجابة تجريبية: افتح لوحة المرحلة وستظهر الفصول المرتبطة بها.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-servants', category: 'إدارة الخدام', question: 'كيف أتابع خدام فصول المرحلة؟', answer: 'إجابة تجريبية: راجع بيانات الخدام من الشاشات المتاحة ضمن صلاحياتك.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-attendance', category: 'الحضور', question: 'كيف أراجع حضور فصول المرحلة؟', answer: 'إجابة تجريبية: افتح الحضور وحدد الاجتماع والفصل المطلوب.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-followup', category: 'المتابعة', question: 'كيف أتابع الحالات على مستوى المرحلة؟', answer: 'إجابة تجريبية: استخدم صفحة المتابعة لمراجعة الحالات التي يمكنك الوصول إليها.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-reports', category: 'التقارير', question: 'كيف أراجع تقارير المرحلة؟', answer: 'إجابة تجريبية: افتح التقارير وحدد المرحلة والفترة الزمنية.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-prep', category: 'التحضير', question: 'كيف أتابع تحضير اجتماعات المرحلة؟', answer: 'إجابة تجريبية: افتح التحضير واختر الاجتماع لمراجعة التحضيرات.', roles: ['stage_leader']),
  HelpFaq(id: 'sl-notebook', category: 'النوتة الروحية', question: 'كيف أراجع متابعة التلاميذ الروحية؟', answer: 'إجابة تجريبية: افتح النوتة الروحية وحدد الفصل لمراجعة السجلات المتاحة.', roles: ['stage_leader']),

  // class_servant — 8 placeholder FAQs
  HelpFaq(id: 'cs-class', category: 'إدارة الفصل', question: 'كيف أصل إلى الفصل المسند إليّ؟', answer: 'إجابة تجريبية: افتح لوحة الخدمة ثم اختر الفصل المرتبط بحسابك.', roles: ['class_servant']),
  HelpFaq(id: 'cs-students', category: 'التلاميذ', question: 'كيف أضيف تلميذًا جديدًا؟', answer: 'إجابة تجريبية: افتح صفحة التلاميذ واستخدم إجراء إضافة تلميذ إذا كان متاحًا.', roles: ['class_servant']),
  HelpFaq(id: 'cs-attendance', category: 'الحضور', question: 'كيف أسجّل حضور الاجتماع؟', answer: 'إجابة تجريبية: افتح الحضور واختر الاجتماع ثم سجّل حالة كل تلميذ.', roles: ['class_servant']),
  HelpFaq(id: 'cs-edit-attendance', category: 'الحضور', question: 'كيف أصحح تسجيل حضور سابق؟', answer: 'إجابة تجريبية: افتح سجل الاجتماع وابحث عن التلميذ ثم راجع خيارات التعديل المتاحة.', roles: ['class_servant']),
  HelpFaq(id: 'cs-followup', category: 'المتابعة', question: 'كيف أسجل متابعة تلميذ؟', answer: 'إجابة تجريبية: افتح المتابعة واختر التلميذ ثم أضف بيانات المتابعة.', roles: ['class_servant']),
  HelpFaq(id: 'cs-prep', category: 'التحضير', question: 'كيف أكتب تحضير الاجتماع؟', answer: 'إجابة تجريبية: افتح صفحة تحضيري وأضف عناصر التحضير للاجتماع.', roles: ['class_servant']),
  HelpFaq(id: 'cs-notebook', category: 'النوتة الروحية', question: 'كيف أضيف ملاحظة في النوتة الروحية؟', answer: 'إجابة تجريبية: افتح النوتة الروحية واختر التلميذ ثم أضف الملاحظة المناسبة.', roles: ['class_servant']),
  HelpFaq(id: 'cs-profile', category: 'الحساب', question: 'كيف أراجع بيانات حسابي؟', answer: 'إجابة تجريبية: افتح حسابي لمراجعة البيانات الشخصية المتاحة.', roles: ['class_servant']),
];

List<HelpFaq> helpFaqsForRole(String? role) => helpFaqs
    .where((faq) => faq.roles.isEmpty || (role != null && faq.roles.contains(role)))
    .toList(growable: false);

/// Arabic-aware normalization for matching FAQ questions, answers and categories.
String normalizeHelpSearch(String value) {
  return value
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ئ', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ة', 'ه')
      .toLowerCase()
      .trim();
}

/// Reuses the role already resolved by the app shell. It deliberately does not
/// initialize the auth/profile provider, so opening Help never starts a request.
final helpFaqsProvider = Provider<List<HelpFaq>>((ref) {
  if (!ref.exists(currentServantProfileProvider)) {
    return helpFaqsForRole(null);
  }
  final profile = ref.watch(currentServantProfileProvider).asData?.value;
  return helpFaqsForRole(profile?.role);
});
