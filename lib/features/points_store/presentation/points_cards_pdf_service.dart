import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/file_download_helper.dart';
import '../domain/entities/points_card.dart';

class PointsCardsPdfService {
  const PointsCardsPdfService();

  static pw.Font? _cachedFont;
  static pw.Font? _cachedBoldFont;

  static Future<pw.Font> _loadArabicFont() async {
    if (_cachedFont != null) return _cachedFont!;
    try {
      _cachedFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/arial.ttf'),
      );
    } catch (_) {
      _cachedFont = pw.Font.helvetica();
    }
    return _cachedFont!;
  }

  static Future<pw.Font> _loadArabicBoldFont() async {
    if (_cachedBoldFont != null) return _cachedBoldFont!;
    try {
      _cachedBoldFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/arial.ttf'),
      );
    } catch (_) {
      _cachedBoldFont = pw.Font.helveticaBold();
    }
    return _cachedBoldFont!;
  }

  /// The scanner contract is the global student UUID, without any prefix/data.
  String qrPayloadFor(PointsCardStudent student) => student.studentId;

  Future<Uint8List> generateSingleCardPdf({
    required PointsCardStudent student,
    required String serviceName,
    required PointsCardsMetric metric,
  }) async {
    final pdf = pw.Document();
    final font = await _loadArabicFont();
    final boldFont = await _loadArabicBoldFont();
    const width = 85.6 * PdfPageFormat.mm;
    const height = 54.0 * PdfPageFormat.mm;
    const format = PdfPageFormat(
      width,
      height,
      marginAll: 2 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: format,
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        build: (_) => _buildCard(
          student: student,
          serviceName: serviceName,
          metric: metric,
          font: font,
          boldFont: boldFont,
          compact: false,
        ),
      ),
    );
    return pdf.save();
  }

  Future<Uint8List> generateSheetPdf({
    required List<PointsCardStudent> students,
    required String serviceName,
    required PointsCardsMetric metric,
  }) async {
    final pdf = pw.Document();
    final font = await _loadArabicFont();
    final boldFont = await _loadArabicBoldFont();
    const cardsPerPage = 8;
    final pageCount = (students.length / cardsPerPage).ceil();

    for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
      final pageStudents = students.skip(pageIndex * cardsPerPage)
          .take(cardsPerPage).toList(growable: false);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(12 * PdfPageFormat.mm),
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          build: (_) => pw.Column(
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.only(bottom: 5),
                margin: const pw.EdgeInsets.only(bottom: 7),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(
                      color: PdfColors.grey400,
                      width: 0.5,
                    ),
                  ),
                ),
                child: pw.Text(
                  'بطاقات النقاط - $serviceName',
                  textDirection: pw.TextDirection.rtl,
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    font: boldFont,
                    fontSize: 10,
                    color: PdfColor.fromHex('00236F'),
                  ),
                ),
              ),
              pw.Expanded(
                child: pw.GridView(
                  crossAxisCount: 2,
                  childAspectRatio: 85.6 / 54.0,
                  crossAxisSpacing: 8 * PdfPageFormat.mm,
                  mainAxisSpacing: 6 * PdfPageFormat.mm,
                  children: [
                    for (final student in pageStudents)
                      _buildCard(
                        student: student,
                        serviceName: serviceName,
                        metric: metric,
                        font: font,
                        boldFont: boldFont,
                        compact: true,
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                  'صفحة ${pageIndex + 1} من $pageCount',
                  style: const pw.TextStyle(
                    fontSize: 6,
                    color: PdfColors.grey600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return pdf.save();
  }

  pw.Widget _buildCard({
    required PointsCardStudent student,
    required String serviceName,
    required PointsCardsMetric metric,
    required pw.Font font,
    required pw.Font boldFont,
    required bool compact,
  }) {
    final date = DateFormat('dd/MM/yyyy').format(student.asOf.toLocal());
    final points = metric.valueFor(student);
    return pw.Container(
      width: double.infinity,
      height: double.infinity,
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(
          color: PdfColor.fromHex('00236F'),
          width: compact ? 1.2 : 1.5,
        ),
      ),
      padding: pw.EdgeInsets.symmetric(
        horizontal: compact ? 6 : 6,
        vertical: compact ? 4 : 4,
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            flex: 5,
            child: pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(3),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: qrPayloadFor(student),
                  width: compact ? 67 : 75,
                  height: compact ? 67 : 75,
                ),
              ),
            ),
          ),
          pw.SizedBox(width: 5),
          pw.Expanded(
            flex: 7,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1.5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('EFF4FF'),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
                  ),
                  child: pw.Text(
                    serviceName,
                    textDirection: pw.TextDirection.rtl,
                    maxLines: 1,
                    style: pw.TextStyle(
                      font: boldFont,
                      fontSize: compact ? 6 : 7,
                      color: PdfColor.fromHex('00236F'),
                    ),
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  student.displayName,
                  textDirection: pw.TextDirection.rtl,
                  maxLines: 2,
                  style: pw.TextStyle(
                    font: boldFont,
                    fontSize: compact ? 8 : 9.5,
                    color: PdfColor.fromHex('0D1C2E'),
                  ),
                ),
                if ((student.className ?? '').isNotEmpty)
                  pw.Text(
                    'الفصل: ${student.className}',
                    textDirection: pw.TextDirection.rtl,
                    maxLines: 1,
                    style: pw.TextStyle(
                      font: font,
                      fontSize: compact ? 6 : 7,
                      color: PdfColors.grey800,
                    ),
                  ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'رصيد النقاط: $points',
                  textDirection: pw.TextDirection.rtl,
                  maxLines: 1,
                  style: pw.TextStyle(
                    font: boldFont,
                    fontSize: compact ? 8 : 9.5,
                    color: PdfColor.fromHex('00236F'),
                  ),
                ),
                pw.Text(
                  'حتى تاريخ $date',
                  textDirection: pw.TextDirection.rtl,
                  maxLines: 1,
                  style: pw.TextStyle(
                    font: font,
                    fontSize: compact ? 5.5 : 6.5,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'الرصيد المعتمد هو المعروض عند الكاشير',
                  textDirection: pw.TextDirection.rtl,
                  maxLines: 2,
                  style: pw.TextStyle(
                    font: font,
                    fontSize: compact ? 4.5 : 5.5,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void downloadPdf({required Uint8List bytes, required String filename}) {
    FileDownloadHelper.downloadBytes(
      bytes: bytes,
      filename: filename,
      mimeType: 'application/pdf',
    );
  }
}
