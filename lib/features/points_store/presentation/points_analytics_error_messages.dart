import '../domain/exceptions/points_analytics_exception.dart';

String pointsAnalyticsErrorMessage(Object error) {
  if (error is! PointsAnalyticsException) {
    return 'تعذر تحميل تحليلات النقاط. حاول مرة أخرى.';
  }

  final code = error.code ?? '';
  final message = error.backendMessage ?? '';

  if (code == '42501' || message.contains('points_analytics_access_denied')) {
    return 'لا تملك صلاحية عرض تحليلات النقاط لهذه الخدمة.';
  }
  if (code == 'P0002' ||
      message.contains('points_analytics_season_not_found')) {
    return 'الموسم المحدد غير موجود أو لم يعد متاحًا.';
  }
  if (code == '22023') {
    if (message.contains('points_analytics_balance_all_seasons_not_allowed')) {
      return 'الرصيد الحالي متاح لموسم واحد فقط؛ اختر موسمًا محددًا.';
    }
    if (message.contains('points_analytics_invalid_metric')) {
      return 'نوع التحليل المحدد غير صالح.';
    }
  }
  return 'تعذر تحميل تحليلات النقاط. حدّث الشاشة وحاول مرة أخرى.';
}
