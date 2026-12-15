import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across auth/admin pages.
abstract final class AuthAdminTourIds {
  // SessionGate (Service picker)
  static const servicePickerHeader = 'session-gate-service-picker';
  static const servicePickerFirstCard = 'session-gate-first-service';
  static const servicePickerLogout = 'session-gate-logout';

  // SystemAdminHomePage
  static const adminHomeOverview = 'system-admin-home-overview';
  static const adminRegistrationsButton = 'system-admin-registrations-button';
  static const adminAddServiceButton = 'system-admin-add-service-button';

  // ServantRegistrationRequestsPage
  static const registrationRequestsOverview = 'servant-registration-requests';
  static const registrationFirstCard = 'servant-registration-first-card';
  static const registrationRefreshButton = 'servant-registration-refresh';
}

/// Guided tour for [SessionGate] service picker.
const sessionGateTour = ScreenTour(
  screenId: 'session_gate',
  steps: [
    TourStepDef(
      targetId: AuthAdminTourIds.servicePickerHeader,
      titleAr: 'اختيار الخدمة',
      bodyAr: 'اختر الخدمة التي تريد الدخول إليها للبدء في إدارتها.',
      expectedLabel: 'اختر الخدمة',
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.servicePickerFirstCard,
      titleAr: 'بطاقة الخدمة',
      bodyAr: 'اضغط على أي خدمة لفتح لوحة المتابعة الخاصة بها.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.servicePickerLogout,
      titleAr: 'تسجيل الخروج',
      bodyAr: 'اضغط هنا لتسجيل الخروج من حسابك الحالي.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تسجيل الخروج',
    ),
  ],
);

/// Guided tour for [SystemAdminHomePage].
final systemAdminHomeTour = ScreenTour(
  screenId: 'system_admin_home',
  rolePredicate: (role) => role == 'super_admin',
  steps: const [
    TourStepDef(
      targetId: AuthAdminTourIds.adminHomeOverview,
      titleAr: 'لوحة مسؤول النظام',
      bodyAr: 'من هنا يمكنك إدارة الخدمات، طلبات التسجيل، وإعدادات النظام العامة.',
      expectedLabel: 'لوحة مسؤول النظام',
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.adminRegistrationsButton,
      titleAr: 'طلبات تسجيل الخدام',
      bodyAr: 'افتح قائمة طلبات التسجيل لمراجعة الخدام الجدد وربطهم بالخدمات.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'طلبات تسجيل الخدام',
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.adminAddServiceButton,
      titleAr: 'إضافة خدمة',
      bodyAr: 'اضغط هنا لإنشاء خدمة جديدة وتحديد اسمها والكنيسة.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'إضافة خدمة',
    ),
  ],
);

/// Guided tour for [ServantRegistrationRequestsPage] (`super_admin` only).
final servantRegistrationRequestsTour = ScreenTour(
  screenId: 'servant_registration_requests',
  rolePredicate: (role) => role == 'super_admin',
  steps: const [
    TourStepDef(
      targetId: AuthAdminTourIds.registrationRequestsOverview,
      titleAr: 'طلبات تسجيل الخدام',
      bodyAr: 'راجع طلبات انضمام الخدام الجدد ووافق عليها أو ارفضها.',
      expectedLabel: 'طلبات تسجيل الخدام',
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.registrationFirstCard,
      titleAr: 'بطاقة الطلب',
      bodyAr: 'اعرض بيانات الخادم واربطه بخدمة أو ارفض الطلب من هنا.',
      expectedKind: TourTargetKind.card,
    ),
    TourStepDef(
      targetId: AuthAdminTourIds.registrationRefreshButton,
      titleAr: 'تحديث الطلبات',
      bodyAr: 'اضغط هنا لتحديث قائمة طلبات التسجيل.',
      expectedKind: TourTargetKind.icon,
      expectedLabel: 'تحديث',
    ),
  ],
);
