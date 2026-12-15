import '../domain/exceptions/points_cards_exception.dart';

String pointsCardsErrorMessage(Object error) {
  if (error is PointsCardsException) {
    final backendCode = error.backendMessage ?? '';
    if (backendCode.contains('points_cards_student_limit_exceeded')) {
      return 'يمكن تصدير 300 طالب كحد أقصى في المرة الواحدة. اختر فصلًا أصغر أو قلّل عدد الطلاب.';
    }
    if (backendCode.contains('authentication_required')) {
      return 'انتهت جلسة تسجيل الدخول. سجّل الدخول مرة أخرى.';
    }
    if (backendCode.contains('service_access_denied')) {
      return 'لا تملك صلاحية تصدير بطاقات هذه الخدمة.';
    }
    return switch (error.code) {
      '28000' => 'انتهت جلسة تسجيل الدخول. سجّل الدخول مرة أخرى.',
      '42501' => 'لا تملك صلاحية عرض بيانات بعض الطلاب.',
      '22023' => 'يمكن تصدير 300 طالب كحد أقصى في المرة الواحدة. اختر فصلًا أصغر أو قلّل عدد الطلاب.',
      _ => 'تعذر تحميل بيانات بطاقات النقاط. حاول مرة أخرى.',
    };
  }
  return 'تعذر إنشاء بطاقات النقاط. تحقق من الاتصال وحاول مرة أخرى.';
}
