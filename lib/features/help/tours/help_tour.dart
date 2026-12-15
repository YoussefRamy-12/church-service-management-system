import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets in [HelpPage].
abstract final class HelpTourIds {
  static const searchField = 'help-search-field';
  static const replayToursButton = 'help-replay-tours-button';
  static const faqList = 'help-faq-list';
}

/// Guided tour for [HelpPage].
const helpTour = ScreenTour(
  screenId: 'help',
  steps: [
    TourStepDef(
      targetId: HelpTourIds.searchField,
      titleAr: 'البحث في المساعدة',
      bodyAr: 'ابحث عن أي سؤال أو ميزة للوصول السريع إلى شرحها.',
    ),
    TourStepDef(
      targetId: HelpTourIds.replayToursButton,
      titleAr: 'إعادة الجولات',
      bodyAr: 'اضغط هنا لإعادة تشغيل جميع الجولات التعريفية من البداية.',
    ),
    TourStepDef(
      targetId: HelpTourIds.faqList,
      titleAr: 'أدلة الميزات والأسئلة الشائعة',
      bodyAr: 'تصفح الأسئلة والإرشادات المرتبطة بدورك في الخدمة.',
    ),
  ],
);
