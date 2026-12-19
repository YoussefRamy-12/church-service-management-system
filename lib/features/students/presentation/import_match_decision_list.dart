import 'package:flutter/material.dart';

import '../domain/entities/student_candidate.dart';
import '../services/excel_student_import_service.dart';

class ImportMatchDecisionList extends StatelessWidget {
  const ImportMatchDecisionList({
    super.key,
    required this.items,
    required this.onLink,
    required this.onCreateNew,
    required this.onSendForReview,
    required this.onSkip,
    this.isBusy = false,
  });

  final List<ExcelNeedsReviewRow> items;
  final void Function(ExcelNeedsReviewRow row, StudentCandidate candidate) onLink;
  final ValueChanged<ExcelNeedsReviewRow> onCreateNew;
  final ValueChanged<ExcelNeedsReviewRow> onSendForReview;
  final ValueChanged<ExcelNeedsReviewRow> onSkip;
  final bool isBusy;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ...items.map((item) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الصف ${item.row.rowNumber}: ${item.row.name}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('الفصل: ${item.row.className ?? 'الفصل المحدد'} • المرحلة: ${item.row.grade ?? '—'}'),
              Text('المدرسة: ${item.row.school ?? '—'} • شماس: ${item.row.isDeacon ? 'نعم' : 'لا'}'),
              Text('تاريخ الالتحاق: ${item.row.enrollmentDate?.toIso8601String().split('T').first ?? 'اليوم'}'),
              if (item.row.generalNotes != null && item.row.generalNotes!.trim().isNotEmpty)
                Text('ملاحظات: ${item.row.generalNotes}'),
              Text('تاريخ الميلاد: ${item.row.birthDate?.toIso8601String().split('T').first ?? '—'} • الهاتف: ${item.row.phone ?? '—'}'),
              ...item.candidates.map((candidate) {
                final similarity = candidate.nameSimilarity <= 1
                    ? (candidate.nameSimilarity * 100).round()
                    : candidate.nameSimilarity.round();
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(alignment: WrapAlignment.spaceBetween, children: [
                          Text(candidate.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Chip(label: Text(candidate.matchStrength == 'strong' ? 'قوي' : 'محتمل')),
                        ]),
                        Text('العمر: ${candidate.age?.toString() ?? '—'} • تشابه الاسم: $similarity%'),
                        Text('تاريخ الميلاد ${candidate.birthDateMatches ? 'مطابق' : 'غير مطابق'} • الهاتف ${candidate.phoneMatches ? 'مطابق' : 'غير مطابق'}'),
                        if (candidate.phoneLast3 != null && candidate.phoneLast3!.isNotEmpty)
                          Text('آخر أرقام الهاتف: ***${candidate.phoneLast3}'),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: isBusy ? null : () => onLink(item, candidate),
                            child: const Text('ربط بهذا الطالب بفصلنا'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              Wrap(spacing: 6, runSpacing: 6, children: [
                OutlinedButton(
                  onPressed: isBusy ? null : () => onCreateNew(item),
                  child: const Text('ليس نفس الطالب - إنشاء طالب جديد'),
                ),
                if (item.candidates.any((c) => c.matchStrength == 'probable') || item.candidates.length > 1)
                  OutlinedButton(
                    onPressed: isBusy ? null : () => onSendForReview(item),
                    child: const Text('إرسال للمراجعة'),
                  ),
                TextButton(
                  onPressed: isBusy ? null : () => onSkip(item),
                  child: const Text('تخطي هذا الصف'),
                ),
              ]),
            ],
          ),
        ),
      )),
    ],
  );
}
