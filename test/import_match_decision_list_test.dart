import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/students/domain/entities/student_candidate.dart';
import 'package:church_service_management_system/features/students/presentation/import_match_decision_list.dart';
import 'package:church_service_management_system/features/students/services/excel_student_import_service.dart';

void main() {
  testWidgets('three decision rows fit at 360x800 and all actions are tappable', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var links = 0;
    var creates = 0;
    var reviews = 0;
    var skips = 0;
    final items = [
      for (var i = 1; i <= 3; i++)
        ExcelNeedsReviewRow(
          row: ParsedStudentRow(
            rowNumber: i + 1, name: 'طالب مطابقة $i',
            birthDate: DateTime(2014, 2, i), grade: 'الخامس',
            className: 'فصل مارمرقس', phone: '0101234567$i',
          ),
          candidates: [
            StudentCandidate(
              studentId: 'candidate-$i', displayName: 'مرشح $i',
              age: 11, nameSimilarity: 0.82, birthDateMatches: true,
              phoneMatches: false, phoneLast3: '23$i',
              matchStrength: 'probable',
            ),
          ],
        ),
    ];

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ImportMatchDecisionList(
            items: items,
            onLink: (_, __) => links++,
            onCreateNew: (_) => creates++,
            onSendForReview: (_) => reviews++,
            onSkip: (_) => skips++,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('ربط بهذا الطالب بفصلنا'), findsNWidgets(3));
    expect(find.text('ليس نفس الطالب - إنشاء طالب جديد'), findsNWidgets(3));
    expect(find.text('إرسال للمراجعة'), findsNWidgets(3));
    expect(find.text('تخطي هذا الصف'), findsNWidgets(3));

    for (final label in [
      'ربط بهذا الطالب بفصلنا',
      'ليس نفس الطالب - إنشاء طالب جديد',
      'إرسال للمراجعة',
      'تخطي هذا الصف',
    ]) {
      final buttons = find.text(label);
      for (var i = 0; i < 3; i++) {
        await tester.ensureVisible(buttons.at(i));
        await tester.tap(buttons.at(i));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }
    expect(links, 3);
    expect(creates, 3);
    expect(reviews, 3);
    expect(skips, 3);
  });
}
