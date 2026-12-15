import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across the attendance feature.
abstract final class AttendanceTourIds {
  // MeetingListPage
  static const meetingList = 'attendance-meeting-list';
  static const firstMeetingCard = 'attendance-first-meeting-card';
  static const refreshMeetingsButton = 'attendance-refresh-meetings-button';
  static const createMeetingButton = 'attendance-create-meeting-button';

  // AttendanceClassPickerPage
  static const classList = 'attendance-class-list';
  static const firstClassTile = 'attendance-first-class-tile';
  static const refreshStagesButton = 'attendance-refresh-stages-button';

  // AttendanceSessionPage
  static const sessionHeader = 'attendance-session-header';
  static const searchFilterBar = 'attendance-search-filter-bar';
  static const firstStudentCheckIn = 'attendance-first-student-check-in';
  static const bottomReviewQrButtons = 'attendance-bottom-review-qr-buttons';

  // QrScanPage
  static const qrScannerReticle = 'attendance-qr-scanner-reticle';
  static const qrManualSearchButton = 'attendance-qr-manual-search-button';
  static const qrCameraSwitchButton = 'attendance-qr-camera-switch-button';

  // MeetingSchedulesPage
  static const addScheduleButton = 'attendance-add-schedule-button';
  static const firstScheduleRow = 'attendance-first-schedule-row';
  static const refreshSchedulesButton = 'attendance-refresh-schedules-button';
}

const _scheduleAllowedRoles = <String>{
  'overall_leader',
  'overall_helper',
  'super_admin',
};

const _classPickerAllowedRoles = <String>{
  'overall_leader',
  'overall_helper',
  'stage_leader',
  'super_admin',
};

/// Guided tour for [MeetingListPage] (default baseline steps).
const meetingListTour = ScreenTour(
  screenId: 'attendance_meeting_list',
  steps: [
    TourStepDef(
      targetId: AttendanceTourIds.meetingList,
      titleAr: 'قائمة الاجتماعات',
      bodyAr: 'هنا تظهر جميع الاجتماعات المتاحة لتسجيل الحضور.',
      expectedKind: TourTargetKind.icon,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstMeetingCard,
      titleAr: 'اختيار الاجتماع',
      bodyAr: 'اضغط على أي اجتماع لفتح قائمة الفصول وبدء التحضير.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.refreshMeetingsButton,
      titleAr: 'تحديث الاجتماعات',
      bodyAr: 'اضغط هنا لتحديث قائمة الاجتماعات ومزامنة البيانات.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث الاجتماعات',
    ),
  ],
);

/// Role-aware tour for [MeetingListPage].
ScreenTour meetingListTourForRole(String role) {
  if (!_scheduleAllowedRoles.contains(role)) return meetingListTour;
  return const ScreenTour(
    screenId: 'attendance_meeting_list',
    steps: [
      TourStepDef(
        targetId: AttendanceTourIds.meetingList,
        titleAr: 'قائمة الاجتماعات',
        bodyAr: 'هنا تظهر جميع الاجتماعات المتاحة لتسجيل الحضور.',
        expectedKind: TourTargetKind.icon,
      ),
      TourStepDef(
        targetId: AttendanceTourIds.firstMeetingCard,
        titleAr: 'اختيار الاجتماع',
        bodyAr: 'اضغط على أي اجتماع لفتح قائمة الفصول وبدء التحضير.',
        expectedKind: TourTargetKind.card,
      ),
      TourStepDef(
        targetId: AttendanceTourIds.refreshMeetingsButton,
        titleAr: 'تحديث الاجتماعات',
        bodyAr: 'اضغط هنا لتحديث قائمة الاجتماعات ومزامنة البيانات.',
        expectedKind: TourTargetKind.icon,
        expectedLabel: 'تحديث الاجتماعات',
      ),
      TourStepDef(
        targetId: AttendanceTourIds.createMeetingButton,
        titleAr: 'اجتماع جديد',
        bodyAr: 'أنشئ اجتماعاً جديداً يدوياً لتسجيل الحضور في غير المواعيد الثابتة.',
        expectedKind: TourTargetKind.button,
        expectedLabel: 'اجتماع جديد',
      ),
    ],
  );
}

/// Guided tour for [AttendanceClassPickerPage].
///
/// Class-scoped roles (`class_leader`, `class_servant`) bypass this screen
/// automatically and open their assigned class session directly.
final attendanceClassPickerTour = ScreenTour(
  screenId: 'attendance_class_picker',
  rolePredicate: (role) => _classPickerAllowedRoles.contains(role),
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.classList,
      titleAr: 'قائمة الفصول',
      bodyAr: 'تصفح المراحل والفصول المتاحة لتسجيل الحضور.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstClassTile,
      titleAr: 'اختيار الفصل',
      bodyAr: 'اضغط على الفصل المطلوب لفتح جلسة تسجيل الحضور.',
      expectedKind: TourTargetKind.listRow,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.refreshStagesButton,
      titleAr: 'تحديث المراحل',
      bodyAr: 'اضغط هنا لتحديث قائمة المراحل والفصول.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث المراحل',
    ),
  ],
);

/// Guided tour for [AttendanceSessionPage].
const attendanceSessionTour = ScreenTour(
  screenId: 'attendance_session',
  steps: [
    TourStepDef(
      targetId: AttendanceTourIds.sessionHeader,
      titleAr: 'معلومات الجلسة',
      bodyAr: 'يعرض هذا الجزء تفاصيل الاجتماع والفصل ونسبة الحضور الحالية.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.searchFilterBar,
      titleAr: 'البحث والتصفية',
      bodyAr: 'ابحث عن مخدوم بالاسم أو صفّ القائمة حسب حالة الحضور.',
      expectedKind: TourTargetKind.field,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstStudentCheckIn,
      titleAr: 'تسجيل الحضور',
      bodyAr: 'اضغط على اسم المخدوم أو بطاقته لتسجيل حضوره فوراً.',
      expectedKind: TourTargetKind.listRow,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.bottomReviewQrButtons,
      titleAr: 'المراجعة ومسح QR',
      bodyAr: 'استخدم هذا الشريط لمراجعة الحضور أو فتح ماسح رمز QR.',
      expectedKind: TourTargetKind.button,
    ),
  ],
);

/// Guided tour for [QrScanPage].
const qrScanTour = ScreenTour(
  screenId: 'attendance_qr_scan',
  steps: [
    TourStepDef(
      targetId: AttendanceTourIds.qrScannerReticle,
      titleAr: 'ماسح رمز QR',
      bodyAr: 'وجّه الكاميرا نحو رمز QR الخاص بالمخدوم لتسجيل حضوره تلقائياً.',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.qrManualSearchButton,
      titleAr: 'البحث اليدوي',
      bodyAr: 'إذا تعذر مسح الرمز، يمكنك البحث عن المخدوم يدوياً من هنا.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'بحث يدوي عن تلميذ بالاسم',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.qrCameraSwitchButton,
      titleAr: 'تبديل الكاميرا',
      bodyAr: 'اضغط هنا للتبديل بين الكاميرا الخلفية والأمامية.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تبديل الكاميرا',
    ),
  ],
);

/// Guided tour for [MeetingSchedulesPage] (restricted to leadership roles).
final meetingSchedulesTour = ScreenTour(
  screenId: 'attendance_meeting_schedules',
  rolePredicate: (role) => _scheduleAllowedRoles.contains(role),
  steps: const [
    TourStepDef(
      targetId: AttendanceTourIds.addScheduleButton,
      titleAr: 'إضافة موعد اجتماع',
      bodyAr: 'أضف جدولاً جديداً للاجتماعات الدورية للخدمة.',
      expectedKind: TourTargetKind.button,
      expectedLabel: 'إضافة اجتماع',
    ),
    TourStepDef(
      targetId: AttendanceTourIds.firstScheduleRow,
      titleAr: 'إدارة المواعيد',
      bodyAr: 'اضغط على أي موعد لتعديله أو متابعة الاجتماعات المرتبطة به.',
      expectedKind: TourTargetKind.listRow,
    ),
    TourStepDef(
      targetId: AttendanceTourIds.refreshSchedulesButton,
      titleAr: 'تحديث الجداول',
      bodyAr: 'اضغط هنا لإعادة تحميل جداول الاجتماعات.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث',
    ),
  ],
);
