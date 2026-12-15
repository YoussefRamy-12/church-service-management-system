import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across the attendance feature.
abstract final class AttendanceTourIds {
  // MeetingListPage
  static const meetingList = 'attendance-meeting-list';
  static const firstMeetingCard = 'attendance-first-meeting-card';

  // AttendanceClassPickerPage
  static const classList = 'attendance-class-list';
  static const firstClassTile = 'attendance-first-class-tile';

  // AttendanceSessionPage
  static const sessionHeader = 'attendance-session-header';
  static const searchFilterBar = 'attendance-search-filter-bar';
  static const firstStudentCheckIn = 'attendance-first-student-check-in';
  static const bottomReviewQrButtons = 'attendance-bottom-review-qr-buttons';

  // QrScanPage
  static const qrScannerReticle = 'attendance-qr-scanner-reticle';
  static const qrManualSearchButton = 'attendance-qr-manual-search-button';

  // MeetingSchedulesPage
  static const addScheduleButton = 'attendance-add-schedule-button';
  static const firstScheduleRow = 'attendance-first-schedule-row';
}

const _scheduleAllowedRoles = <String>{
  'overall_leader',
  'overall_helper',
  'super_admin',
};

/// Guided tour for [MeetingListPage].
final meetingListTour = const ScreenTour(
  screenId: 'attendance_meeting_list',
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.meetingList,
      titleAr: 'قائمة الاجتماعات',
      bodyAr: 'هنا تظهر جميع الاجتماعات المتاحة لتسجيل الحضور.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstMeetingCard,
      titleAr: 'اختيار الاجتماع',
      bodyAr: 'اضغط على أي اجتماع لفتح قائمة الفصول والبدء في تسجيل الحضور.',
    ),
  ],
);

/// Guided tour for [AttendanceClassPickerPage].
final attendanceClassPickerTour = const ScreenTour(
  screenId: 'attendance_class_picker',
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.classList,
      titleAr: 'قائمة الفصول',
      bodyAr: 'تصفح المراحل والفصول المتاحة لتسجيل الحضور.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstClassTile,
      titleAr: 'اختيار الفصل',
      bodyAr: 'اختر الفصل المطلوب لفتح جلسة تسجيل الحضور.',
    ),
  ],
);

/// Guided tour for [AttendanceSessionPage].
final attendanceSessionTour = const ScreenTour(
  screenId: 'attendance_session',
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.sessionHeader,
      titleAr: 'معلومات الجلسة',
      bodyAr: 'يعرض هذا الجزء تفاصيل الاجتماع والفصل ونسبة الحضور الحالية.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.searchFilterBar,
      titleAr: 'البحث والتصفية',
      bodyAr: 'ابحث عن مخدوم بالاسم أو صفّ القائمة حسب حالة الحضور.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstStudentCheckIn,
      titleAr: 'تسجيل الحضور',
      bodyAr: 'اضغط على اسم المخدوم أو زر التحضير لتسجيل حضوره فوراً.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.bottomReviewQrButtons,
      titleAr: 'المراجعة ومسح QR',
      bodyAr: 'استخدم هذا الشريط لمراجعة الحضور أو فتح ماسح رمز QR.',
    ),
  ],
);

/// Guided tour for [QrScanPage].
final qrScanTour = const ScreenTour(
  screenId: 'attendance_qr_scan',
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.qrScannerReticle,
      titleAr: 'ماسح رمز QR',
      bodyAr: 'وجّه الكاميرا نحو رمز QR الخاص بالمخدوم لتسجيل حضوره تلقائياً.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.qrManualSearchButton,
      titleAr: 'البحث اليدوي',
      bodyAr: 'إذا تعذر مسح الرمز، يمكنك البحث عن المخدوم يدوياً من هنا.',
    ),
  ],
);

/// Guided tour for [MeetingSchedulesPage] (restricted to leadership roles).
final meetingSchedulesTour = const ScreenTour(
  screenId: 'attendance_meeting_schedules',
  rolePredicate: (role) => _scheduleAllowedRoles.contains(role),
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.addScheduleButton,
      titleAr: 'إضافة موعد اجتماع',
      bodyAr: 'أضف جدولاً جديداً للاجتماعات الدورية للخدمة.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstScheduleRow,
      titleAr: 'إدارة المواعيد',
      bodyAr: 'اضغط على أي موعد لتعديله أو متابعة الاجتماعات المرتبطة به.',
    ),
  ],
);
