import '../../../../core/tour/tour.dart';

/// Guided tour definitions for the Students feature screens.
class StudentsTours {
  StudentsTours._();

  static const String studentsScreenId = 'students';
  static const String classStudentsScreenId = 'class_students';
  static const String addStudentScreenId = 'add_student';
  static const String studentDetailsScreenId = 'student_details';
  static const String importStudentsExcelScreenId = 'import_students_excel';
  static const String studentQrCardsScreenId = 'student_qr_cards';

  /// Tour for [StudentsPage].
  static ScreenTour studentsTour({required bool canAdd}) => ScreenTour(
    // Keep this literal: the route coverage audit reads ScreenTour screen IDs.
    screenId: 'students',
    steps: [
      const TourStepDef(
        targetId: 'students_search',
        titleAr: 'البحث عن تلميذ',
        bodyAr: 'ابحث عن التلاميذ بالاسم أو رقم الهاتف لتصل إلى الملف المطلوب بسرعة.',
      ),
      const TourStepDef(
        targetId: 'students_status_filter',
        titleAr: 'تصفية حسب حالة الاعتماد',
        bodyAr: 'استخدم هذه الاختيارات لعرض كل التلاميذ أو المعتمدين أو المنتظر اعتمادهم.',
      ),
      const TourStepDef(
        targetId: 'students_first_row',
        titleAr: 'قائمة التلاميذ',
        bodyAr: 'اضغط على اسم التلميذ لفتح ملفه وسجل الحضور والافتقاد.',
      ),
      TourStepDef(
        targetId: 'students_add',
        titleAr: 'إضافة تلميذ',
        bodyAr: 'من هنا يمكنك تسجيل تلميذ جديد في الخدمة.',
        permissionPredicate: () => canAdd,
      ),
      TourStepDef(
        targetId: 'students_import_excel',
        titleAr: 'استيراد من Excel',
        bodyAr: 'استورد قائمة تلاميذ دفعة واحدة من ملف Excel ثم راجع البيانات.',
        permissionPredicate: () => canAdd,
      ),
    ],
  );

  /// Tour for [ClassStudentsPage].
  static ScreenTour classStudentsTour() => const ScreenTour(
        screenId: classStudentsScreenId,
        steps: [
          TourStepDef(
            targetId: 'class_students_header',
            titleAr: 'بيانات الفصل',
            bodyAr: 'يعرض هذا الشريط اسم الفصل الحالي وعدد التلاميذ.',
          ),
          TourStepDef(
            targetId: 'class_students_search',
            titleAr: 'بحث داخل الفصل',
            bodyAr: 'ابحث سريعاً عن أي تلميذ داخل هذا الفصل.',
          ),
          TourStepDef(
            targetId: 'class_students_first_row',
            titleAr: 'قائمة التلاميذ',
            bodyAr: 'اضغط على اسم التلميذ لفتح صفحته التفصيلية.',
          ),
          TourStepDef(
            targetId: 'class_students_qr_export',
            titleAr: 'بطاقات QR للفصل',
            bodyAr: 'حمّل ملف PDF يحتوي على بطاقات QR لجميع تلاميذ الفصل.',
          ),
        ],
      );

  /// Tour for [AddStudentPage].
  static ScreenTour addStudentTour() => const ScreenTour(
        screenId: addStudentScreenId,
        steps: [
          TourStepDef(
            targetId: 'add_student_name',
            titleAr: 'اسم التلميذ',
            bodyAr: 'أدخل الاسم الكامل للتلميذ.',
          ),
          TourStepDef(
            targetId: 'add_student_class_picker',
            titleAr: 'اختيار الفصل',
            bodyAr: 'اختر المرحلة والفصل المناسبين للتلميذ.',
          ),
          TourStepDef(
            targetId: 'add_student_submit',
            titleAr: 'حفظ البيانات',
            bodyAr: 'اضغط هنا لحفظ بيانات التلميذ وإضافته للنظام.',
          ),
        ],
      );

  /// Tour for [StudentDetailsPage] and [StudentEditDialog].
  static ScreenTour studentDetailsTour({
    required bool canEdit,
    bool canApprove = false,
  }) => ScreenTour(
        screenId: studentDetailsScreenId,
        steps: [
          const TourStepDef(
            targetId: 'student_details_header',
            titleAr: 'ملف التلميذ',
            bodyAr: 'يعرض هذا القسم اسم التلميذ وحالته وبياناته الأساسية.',
          ),
          const TourStepDef(
            targetId: 'student_tab_attendance',
            titleAr: 'سجل الحضور',
            bodyAr: 'تابع حضور وغياب التلميذ في الاجتماعات والأنشطة.',
          ),
          const TourStepDef(
            targetId: 'student_tab_follow_up',
            titleAr: 'سجل الافتقاد',
            bodyAr: 'استعرض وسجّل مكالمات وزيارات الافتقاد الخاصة بالتلميذ.',
          ),
          TourStepDef(
            targetId: 'student_approve',
            titleAr: 'اعتماد طلب التسجيل',
            bodyAr: 'راجع بيانات الطلب ثم اعتمده إذا كانت البيانات مستوفاة.',
            permissionPredicate: () => canApprove,
          ),
          TourStepDef(
            targetId: 'student_edit',
            titleAr: 'تعديل البيانات',
            bodyAr: 'عدّل بيانات التلميذ الأساسية من هنا.',
            permissionPredicate: () => canEdit,
          ),
          TourStepDef(
            targetId: 'student_archive',
            titleAr: 'أرشفة التلميذ',
            bodyAr: 'يمكنك أرشفة التلميذ أو نقله لفصل آخر من قائمة الخيارات.',
            permissionPredicate: () => canEdit,
          ),
          const TourStepDef(
            targetId: 'student_qr_export',
            titleAr: 'بطاقة QR للتلميذ',
            bodyAr: 'استخدم رمز QR لتسجيل الحضور السريع أو حمّل البطاقة كملف PDF.',
          ),
        ],
      );

  /// Tour for [ImportStudentsExcelPage].
  static ScreenTour importStudentsExcelTour() => const ScreenTour(
        screenId: importStudentsExcelScreenId,
        steps: [
          TourStepDef(
            targetId: 'import_excel_file_picker',
            titleAr: 'اختيار ملف Excel',
            bodyAr: 'اضغط لاختيار ملف Excel يحتوي على بيانات التلاميذ.',
          ),
          TourStepDef(
            targetId: 'import_excel_confirm',
            titleAr: 'معاينة وتأكيد الاستيراد',
            bodyAr: 'راجع الصفوف الصالحة والأخطاء ثم اضغط لتأكيد الاستيراد.',
          ),
        ],
      );
}
