import '../domain/exceptions/points_store_rpc_exception.dart';

String pointsStorePosErrorMessage(Object error) {
  if (error is! PointsStoreRpcException) {
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }

  if (error.unknownOutcome) {
    return 'تعذر التأكد من نتيجة العملية. أعد المحاولة بنفس العملية، وإذا استمرت المشكلة فتحقق من «عملياتي الأخيرة» قبل تنفيذ العملية مرة أخرى.';
  }

  final code = error.code ?? '';
  final message = error.backendMessage ?? '';

  if (code == '42501') {
    if (message.contains('only_original_cashier_or_service_admin_can_undo')) {
      return 'لا يمكنك التراجع عن عملية خصم نفذها خادم آخر.';
    }
    return 'انتهت صلاحية نقطة البيع لهذا الحساب أو لا تملك إذن تنفيذ هذه العملية. حدّث الصلاحيات وحاول مرة أخرى.';
  }
  if (code == 'P0002') {
    if (message.contains('student_not_member_of_service')) {
      return 'هذا التلميذ غير مسجل في هذه الخدمة.';
    }
    if (message.contains('student_not_active_member')) {
      return 'اشتراك هذا التلميذ غير نشط في الخدمة.';
    }
    if (message.contains('open_points_season_not_found')) {
      return 'لا توجد فترة نقاط مفتوحة حاليًا لهذه الخدمة.';
    }
    if (message.contains('spend_season_is_closed')) {
      return 'لا يمكن التراجع عن العملية لأن فترة النقاط الخاصة بها أُغلقت.';
    }
    if (message.contains('spend_transaction_not_found')) {
      return 'عملية الخصم المطلوبة غير موجودة.';
    }
    if (message.contains('student_membership_not_found')) {
      return 'تعذر العثور على اشتراك التلميذ المرتبط بهذه العملية.';
    }
    return 'تعذر العثور على التلميذ أو العملية المطلوبة.';
  }
  if (code == 'P0001' && message.contains('insufficient_points')) {
    return 'الرصيد غير كافٍ لإتمام عملية الشراء.';
  }
  if (code == '22023') {
    if (message.contains('invalid_points_amount')) {
      return 'المبلغ يجب أن يكون من 1 إلى 1000 نقطة.';
    }
    if (message.contains('points_store_note_too_long')) {
      return 'الملاحظة يجب ألا تتجاوز 200 حرف.';
    }
    if (message.contains('transaction_is_not_a_spend')) {
      return 'لا يمكن التراجع إلا عن عملية خصم.';
    }
    if (message.contains('operation_id_required')) {
      return 'تعذر إنشاء رقم العملية. أعد المحاولة.';
    }
    return 'بيانات العملية غير صحيحة.';
  }
  if (code == '23505') {
    if (message.contains('spend_already_refunded_or_operation_id_conflict')) {
      return 'تم رد قيمة هذه العملية بالفعل أو تعارض رقم العملية. حدّث «عملياتي الأخيرة».';
    }
    if (message.contains('spend_already_refunded')) {
      return 'تم رد قيمة هذه العملية بالفعل.';
    }
    if (message.contains('operation_id_conflict')) {
      return 'تعارض رقم العملية مع عملية أخرى. لا تحاول الخصم مرة أخرى قبل مراجعة «عملياتي الأخيرة».';
    }
    return 'تعذر تنفيذ العملية بسبب تعارض في البيانات.';
  }
  if (code == '55000') {
    if (message.contains('pos_undo_window_expired')) {
      return 'انتهت مهلة التراجع عن عملية الخصم (10 دقائق).';
    }
    if (message.contains('spend_season_is_closed')) {
      return 'لا يمكن التراجع عن العملية لأن فترة النقاط الخاصة بها أُغلقت.';
    }
    return 'لم تعد هذه العملية قابلة للتنفيذ.';
  }

  return 'تعذر تنفيذ العملية. حدّث الشاشة وحاول مرة أخرى.';
}
