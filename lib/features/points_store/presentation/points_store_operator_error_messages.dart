import '../domain/exceptions/points_store_operator_exception.dart';

String pointsStoreOperatorErrorMessage(Object error) {
  if (error is! PointsStoreOperatorException) {
    return 'تعذر تحديث صلاحية نقطة البيع. تحقق من الاتصال وحاول مرة أخرى.';
  }

  final message = error.backendMessage;
  if (error.code == '42501' &&
      message.contains('points_store_operator_grant_not_authorized')) {
    return 'ليس لديك صلاحية منح إذن نقطة البيع لهذه الخدمة.';
  }
  if (error.code == '22023' &&
      message.contains('target_must_be_active_servant_in_service')) {
    return 'لا يمكن منح الإذن إلا لخادم نشط في هذه الخدمة.';
  }
  if (error.code == '42501' &&
      message.contains('points_store_operator_revoke_not_authorized')) {
    return 'ليس لديك صلاحية إلغاء إذن نقطة البيع لهذه الخدمة.';
  }
  if (error.code == 'P0002' &&
      message.contains('active_points_store_operator_not_found')) {
    return 'هذا الخادم لا يملك إذن نقطة البيع حاليًا.';
  }
  if (error.code == '42501') {
    return 'ليس لديك صلاحية تنفيذ هذا الإجراء.';
  }
  return 'تعذر تحديث صلاحية نقطة البيع. تحقق من الاتصال وحاول مرة أخرى.';
}
