import 'package:church_service_management_system/core/tour/tour.dart';

/// Target IDs for [TourTarget] widgets across auth/admin pages.
abstract final class AuthAdminTourIds {
  // SessionGate (Service picker)
  static const servicePickerHeader = 'session-gate-service-picker';

  // SystemAdminHomePage
  static const adminHomeOverview = 'system-admin-home-overview';

  // ServantRegistrationRequestsPage
  static const registrationRequestsOverview = 'servant-registration-requests';
}

/// Guided tour for [SessionGate] service picker.
final sessionGateTour = const ScreenTour(
  screenId: 'session_gate',
  steps: const [
    TourStepDef(
      targetId: AuthAdminTourIds.servicePickerHeader,
      titleAr: 'اختيار الخدمة',
      bodyAr: 'اختر الخدمة التي تريد الدخول إليها للبدء في إدارتها.',
    ),
  ],
);

/// Guided tour for [SystemAdminHomePage].
final systemAdminHomeTour = const ScreenTour(
  screenId: 'system_admin_home',
  rolePredicate: (role) => role == 'super_admin',
  steps: const [
    TourStepDef(
      targetId: AuthAdminTourIds.adminHomeOverview,
      titleAr: 'لوحة مدير النظام',
      bodyAr: 'من هنا يمكنك إدارة الخدمات، طلبات التسجيل، وإعدادات النظام العامة.',
    ),
  ],
);

/// Guided tour for [ServantRegistrationRequestsPage] (`super_admin` only).
final servantRegistrationRequestsTour = const ScreenTour(
  screenId: 'servant_registration_requests',
  rolePredicate: (role) => role == 'super_admin',
  steps: const [
    TourStepDef(
      targetId: AuthAdminTourIds.registrationRequestsOverview,
      titleAr: 'طلبات تسجيل الخدام',
      bodyAr: 'راجع طلبات انضمام الخدام الجدد ووافق عليها أو ارفضها.',
    ),
  ],
);
