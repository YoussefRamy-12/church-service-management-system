import 'dart:convert';

import 'package:church_service_management_system/features/points_store/domain/entities/points_card.dart';
import 'package:church_service_management_system/features/points_store/presentation/points_cards_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const service = PointsCardsPdfService();

  PointsCardStudent student({
    String id = '00000000-0000-0000-0000-000000000001',
    String name = 'كيرلس أمير عزيز',
    int balance = 0,
    int earned = 0,
  }) => PointsCardStudent(
    studentId: id,
    displayName: name,
    className: 'فصل مارمرقس',
    balance: balance,
    earnedTotal: earned,
    asOf: DateTime.utc(2026, 12, 15, 12),
    asOfDateCairo: '15/12/2026',
  );

  int pageCount(List<int> bytes) {
    final source = latin1.decode(bytes);
    return RegExp(r'/Type\s*/Page\b').allMatches(source).length;
  }

  test('single CR80 card creates non-empty PDF and QR payload is UUID only', () async {
    final row = student(balance: 75, earned: 100);
    final bytes = await service.generateSingleCardPdf(
      student: row,
      serviceName: 'خدمة ابتدائي',
      metric: PointsCardsMetric.currentBalance,
    );
    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(service.qrPayloadFor(row), row.studentId);
  });

  test('A4 sheet page count is ceil(student count / 8)', () async {
    final rows = List.generate(
      9,
      (index) => student(
        id: '00000000-0000-0000-0000-${index.toString().padLeft(12, '0')}',
        name: 'طالب اختبار $index',
      ),
    );
    final bytes = await service.generateSheetPdf(
      students: rows,
      serviceName: 'خدمة ابتدائي',
      metric: PointsCardsMetric.currentBalance,
    );
    expect(bytes, isNotEmpty);
    expect(pageCount(bytes), 2);
  });

  test('long Arabic name and zero balance do not throw', () async {
    final row = student(
      name: 'تلميذ طويل الاسم '.padRight(180, 'م'),
      balance: 0,
      earned: 0,
    );
    final bytes = await service.generateSingleCardPdf(
      student: row,
      serviceName: 'خدمة التربية الكنسية',
      metric: PointsCardsMetric.currentBalance,
    );
    expect(bytes, isNotEmpty);
  });
}
