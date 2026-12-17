import '../domain/manual_bonus_exception.dart';

String manualBonusErrorMessage(Object error) {
  if (error is! ManualBonusException) {
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }
  if (error.unknownOutcome) {
    return 'تعذر التأكد من نتيجة العملية. أعد المحاولة دون تغيير البيانات حتى لا تُسجل مكافأة مكررة.';
  }

  final code = error.code ?? '';
  final message = error.backendMessage ?? '';

  if (code == '55000') {
    if (message.contains('module_disabled:bonus_points')) {
      return 'وحدة نقاط المكافآت غير مفعّلة في هذه الخدمة.';
    }
    if (message.contains('manual_bonus_season_is_closed')) {
      return 'لا يمكن عكس المكافأة لأن موسم النقاط الذي سُجلت فيه مغلق.';
    }
    return 'لا يمكن تنفيذ العملية في الحالة الحالية.';
  }
  if (code == '42501') {
    if (message.contains('manual_bonus_not_allowed')) {
      return 'ليس لديك صلاحية تسجيل مكافأة إضافية لهذا التلميذ.';
    }
    if (message.contains('student_out_of_scope')) {
      return 'هذا التلميذ خارج نطاق الفصل أو المرحلة المسموح لك بخدمتها.';
    }
    if (message.contains('manual_bonus_reversal_not_allowed')) {
      return 'عكس المكافآت متاح لأمين الخدمة أو مسؤول النظام فقط.';
    }
    return 'ليس لديك صلاحية تنفيذ هذا الإجراء.';
  }
  if (code == 'P0002') {
    if (message.contains('open_points_season_not_found')) {
      return 'لا توجد فترة نقاط مفتوحة حاليًا لهذه الخدمة.';
    }
    if (message.contains('student_not_active_member')) {
      return 'اشتراك هذا التلميذ غير نشط في الخدمة.';
    }
    if (message.contains('student_not_member_of_service')) {
      return 'هذا التلميذ غير مسجل في هذه الخدمة.';
    }
    return 'تعذر العثور على بيانات المكافأة أو إعدادات الخدمة.';
  }
  if (code == '22023') {
    if (message.contains('invalid_bonus_points_amount')) {
      return 'عدد النقاط يجب أن يكون من 1 إلى الحد الأقصى المحدد للخدمة.';
    }
    if (message.contains('manual_bonus_reason_required') ||
        message.contains('manual_bonus_reversal_reason_required')) {
      return 'سبب المكافأة أو العكس مطلوب، ويجب ألا يتجاوز 200 حرف.';
    }
    if (message.contains('bonus_points_invalid_maximum')) {
      return 'الحد الأقصى يجب أن يكون بين صفر و1000 نقطة.';
    }
    if (message.contains('bonus_points_invalid_roles')) {
      return 'اختر أدوارًا صحيحة من الأدوار المتاحة.';
    }
    return 'راجع البيانات المدخلة وحاول مرة أخرى.';
  }
  if (code == '23505') {
    if (message.contains('bonus_already_reversed')) {
      return 'تم عكس هذه المكافأة من قبل.';
    }
    if (message.contains('operation_id_conflict')) {
      return 'تعارض رقم العملية مع بيانات عملية أخرى. حدّث سجل المكافآت قبل المحاولة مجددًا.';
    }
    return 'تعارضت العملية مع سجل موجود بالفعل.';
  }
  return 'تعذر تنفيذ العملية. حدّث الشاشة وحاول مرة أخرى.';
}
