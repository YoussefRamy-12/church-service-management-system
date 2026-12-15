import '../domain/exceptions/points_season_reset_exception.dart';

String pointsSeasonResetErrorMessage(Object error) {
  if (error is PointsSeasonResetWrongPasswordException) {
    return 'تعذر التحقق من كلمة المرور. راجع البيانات وحاول مرة أخرى.';
  }
  if (error is PointsSeasonResetTooManyAttemptsException) {
    return 'تم تجاوز عدد المحاولات المسموح. حاول مرة أخرى بعد 15 دقيقة.';
  }
  if (error is PointsSeasonResetUnauthorizedException) {
    return 'لا تملك صلاحية إعادة تعيين نقاط هذه الخدمة.';
  }
  if (error is PointsSeasonResetNameMismatchException) {
    return 'اسم الخدمة غير مطابق. اكتبه كما يظهر تمامًا.';
  }
  if (error is PointsSeasonResetNotSignedInException) {
    return 'انتهت جلسة تسجيل الدخول. سجّل الدخول مرة أخرى.';
  }
  if (error is PointsSeasonResetNoOpenSeasonException) {
    return 'لا يوجد موسم نقاط مفتوح لإعادة تعيينه.';
  }
  if (error is PointsSeasonResetOfflineException) {
    return 'هذه الشاشة تحتاج اتصالاً بالإنترنت';
  }
  return 'تعذر إعادة تعيين الموسم. حاول مرة أخرى لاحقًا.';
}
