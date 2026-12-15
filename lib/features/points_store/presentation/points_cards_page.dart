import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/ui/app_ui.dart';
import '../domain/entities/points_card.dart';
import 'points_analytics_providers.dart';
import 'points_cards_export_dialog.dart';
import 'points_cards_providers.dart';

class PointsCardsPage extends ConsumerStatefulWidget {
  const PointsCardsPage({
    super.key,
    required this.serviceId,
    required this.loadServiceName,
    required this.loadClasses,
  });

  final String serviceId;
  final Future<String> Function() loadServiceName;
  final Future<List<PointsCardsClass>> Function() loadClasses;

  @override
  ConsumerState<PointsCardsPage> createState() => _PointsCardsPageState();
}

class _PointsCardsPageState extends ConsumerState<PointsCardsPage> {
  static const _allClasses = '__all_classes__';
  String _serviceName = 'خدمة التربية الكنسية';
  List<PointsCardsClass> _classes = const [];
  String _selectedClassId = _allClasses;
  bool _loading = true;
  bool _failed = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  Future<void> _loadOptions() async {
    try {
      final online = await ref.read(pointsCardsConnectivityProvider).isOnline;
      if (!online) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _offline = true;
          _failed = false;
        });
        return;
      }
      final values = await Future.wait([
        widget.loadServiceName(),
        widget.loadClasses(),
      ]);
      if (!mounted) return;
      setState(() {
        _serviceName = values[0] as String;
        _classes = values[1] as List<PointsCardsClass>;
        _loading = false;
        _failed = false;
        _offline = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  String? get _selectedClassName {
    for (final item in _classes) {
      if (item.id == _selectedClassId) return item.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(
      pointsStoreAnalyticsAccessProvider(widget.serviceId),
    );
    return access.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _denied(),
      data: (allowed) {
        if (!allowed) return _denied();
        return AppContent(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const ResponsiveHeaderRow(
                title: 'بطاقات النقاط',
                subtitle: 'تصدير بطاقات الطلاب بقيم النقاط المعتمدة حتى تاريخ التصدير',
              ),
              const SizedBox(height: 18),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_offline)
                EmptyState(
                  icon: Icons.wifi_off_rounded,
                  title: 'غير متصل بالإنترنت',
                  message: 'تصدير بطاقات النقاط يحتاج اتصالاً بالإنترنت',
                  action: OutlinedButton.icon(
                    onPressed: _loadOptions,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                )
              else if (_failed)
                EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'تعذر تحميل بيانات الخدمة',
                  message: 'حاول تحديث الصفحة أو تحقق من الاتصال.',
                  action: OutlinedButton.icon(
                    onPressed: _loadOptions,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  key: const Key('points_cards_class_selector'),
                  initialValue: _selectedClassId,
                  decoration: const InputDecoration(
                    labelText: 'الفصل',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: _allClasses,
                      child: Text('كل الفصول'),
                    ),
                    for (final item in _classes)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(item.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _selectedClassId = value);
                  },
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('points_cards_export_all'),
                  onPressed: () => showPointsCardsExportDialog(
                    context,
                    serviceId: widget.serviceId,
                    serviceName: _serviceName,
                    classId: _selectedClassId == _allClasses
                        ? null
                        : _selectedClassId,
                    className: _selectedClassId == _allClasses
                        ? 'كل الفصول'
                        : _selectedClassName,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('تصدير بطاقات النقاط'),
                ),
                const SizedBox(height: 10),
                Text(
                  'يمكن تصدير 300 طالب كحد أقصى في المرة الواحدة.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _denied() => const EmptyState(
    icon: Icons.lock_outline_rounded,
    title: 'غير مسموح',
    message: 'بطاقات النقاط متاحة لمسؤول النظام وقيادة الخدمة فقط.',
  );
}
