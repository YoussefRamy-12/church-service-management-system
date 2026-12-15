import '../domain/exceptions/points_cards_exception.dart';

String pointsCardsErrorMessage(Object error) {
  if (error is PointsCardsException) {
    return switch (error.code) {
      'points_cards_student_limit_exceeded' =>
        'يمكن تصدير 300 طالب كحد أقصى في المرة الواحدة. اختر فصلًا أصغر أو قلّل عدد الطلاب.',
      'authentication_required' =>
        'انتهت جلسة تسجيل الدخول. سجّل الدخول مرة أخرى.',
      'service_access_denied' =>
        'لا تملك صلاحية تصدير بطاقات هذه الخدمة.',
      '42501' => 'لا تملك صلاحية عرض بيانات بعض الطلاب.',
      _ => 'تعذر تحميل بيانات بطاقات النقاط. حاول مرة أخرى.',
    };
  }
  return 'تعذر إنشاء بطاقات النقاط. تحقق من الاتصال وحاول مرة أخرى.';
}
