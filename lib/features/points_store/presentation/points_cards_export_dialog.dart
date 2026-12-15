import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/entities/points_card.dart';
import 'points_cards_error_messages.dart';
import 'points_cards_providers.dart';

Future<void> showPointsCardsExportDialog(
  BuildContext context, {
  required String serviceId,
  required String serviceName,
  String? classId,
  String? className,
  List<String>? studentIds,
  bool singleStudent = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => PointsCardsExportDialog(
      serviceId: serviceId,
      serviceName: serviceName,
      classId: classId,
      className: className,
      studentIds: studentIds,
      singleStudent: singleStudent,
    ),
  );
}

class PointsCardsExportDialog extends ConsumerStatefulWidget {
  const PointsCardsExportDialog({
    super.key,
    required this.serviceId,
    required this.serviceName,
    this.classId,
    this.className,
    this.studentIds,
    this.singleStudent = false,
  });

  final String serviceId;
  final String serviceName;
  final String? classId;
  final String? className;
  final List<String>? studentIds;
  final bool singleStudent;

  @override
  ConsumerState<PointsCardsExportDialog> createState() =>
      _PointsCardsExportDialogState();
}

class _PointsCardsExportDialogState
    extends ConsumerState<PointsCardsExportDialog> {
  PointsCardsMetric _metric = PointsCardsMetric.currentBalance;
  bool _exporting = false;
  bool _empty = false;
  String? _error;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() {
      _exporting = true;
      _empty = false;
      _error = null;
    });
    try {
      final online = await ref.read(pointsCardsConnectivityProvider).isOnline;
      if (!mounted) return;
      if (!online) {
        setState(() => _error = 'تصدير بطاقات النقاط يحتاج اتصالاً بالإنترنت');
        return;
      }

      // Every export calls the online RPC directly. No local roster or points
      // cache is consulted for card data.
      final cards = await ref.read(pointsCardsRepositoryProvider).getCardsData(
        serviceId: widget.serviceId,
        classId: widget.classId,
        studentIds: widget.studentIds,
      );
      if (!mounted) return;
      if (cards.isEmpty) {
        setState(() => _empty = true);
        return;
      }

      final ordered = [...cards]..sort((a, b) {
        final byClass = (a.className ?? '').compareTo(b.className ?? '');
        return byClass != 0 ? byClass : a.displayName.compareTo(b.displayName);
      });
      final pdf = ref.read(pointsCardsPdfServiceProvider);
      final bytes = widget.singleStudent
          ? await pdf.generateSingleCardPdf(
              student: ordered.first,
              serviceName: widget.serviceName,
              metric: _metric,
            )
          : await pdf.generateSheetPdf(
              students: ordered,
              serviceName: widget.serviceName,
              metric: _metric,
            );
      if (!mounted) return;
      final date = DateFormat('yyyyMMdd').format(DateTime.now());
      final safeService = widget.serviceName
          .replaceAll(RegExp(r'[^a-zA-Z0-9\u0600-\u06FF-]+'), '-')
          .replaceAll(RegExp(r'-+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      pdf.downloadPdf(
        bytes: bytes,
        filename: 'points-cards-${safeService.isEmpty ? 'service' : safeService}-$date.pdf',
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('تم إنشاء بطاقات النقاط لعدد ${ordered.length} طالب.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = pointsCardsErrorMessage(error));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تصدير بطاقات النقاط'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('اختر قيمة النقاط التي ستظهر على البطاقة:'),
            const SizedBox(height: 8),
            RadioGroup<PointsCardsMetric>(
              groupValue: _metric,
              onChanged: (value) {
                if (_exporting || value == null) return;
                setState(() => _metric = value);
              },
              child: const Column(
                children: [
                  RadioListTile<PointsCardsMetric>(
                    key: Key('points_cards_metric_balance'),
                    contentPadding: EdgeInsets.zero,
                    value: PointsCardsMetric.currentBalance,
                    title: Text('الرصيد الحالي'),
                  ),
                  RadioListTile<PointsCardsMetric>(
                    key: Key('points_cards_metric_earned'),
                    contentPadding: EdgeInsets.zero,
                    value: PointsCardsMetric.seasonEarned,
                    title: Text('إجمالي المكتسب في الموسم'),
                  ),
                ],
              ),
            ),
            Text(
              'الرصيد الحالي يشمل المكتسب والمرتجعات والمصروفات والتعديلات؛ إجمالي المكتسب يجمع عمليات الكسب والتعديلات فقط.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (widget.className != null) ...[
              const SizedBox(height: 8),
              Text('النطاق: ${widget.className}'),
            ],
            if (_exporting) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
              const Center(child: Text('جاري تجهيز البطاقات...')),
            ],
            if (_empty) ...[
              const SizedBox(height: 12),
              const Text('لا يوجد طلاب نشطون في هذا النطاق لإنشاء بطاقات لهم.'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('points_cards_export_error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _exporting ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          key: const Key('points_cards_export_confirm'),
          onPressed: _exporting ? null : _export,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('تصدير PDF'),
        ),
      ],
    );
  }
}
