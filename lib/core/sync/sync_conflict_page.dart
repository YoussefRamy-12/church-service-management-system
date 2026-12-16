import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/ui/app_ui.dart';
import '../../app/ui/components/status_chip.dart';
import '../config/config_provider.dart';
import '../tour/tour.dart';
import 'sync_engine_provider.dart';
import 'sync_queue_repository.dart';
import 'sync_tours.dart';

class SyncConflictPage extends ConsumerWidget {
  const SyncConflictPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(syncQueueRepositoryProvider);
    final offlineSyncEnabled = ref.watch(offlineSyncEnabledProvider);
    return Scaffold(
      appBar: AppBar(
        title: TourTarget(
          id: SyncTourIds.syncConflictOverview,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: const Text('تعارضات المزامنة'),
          ),
        ),
        actions: [
          TourTarget(
            id: SyncTourIds.syncConflictsRetryAllButton,
            child: IconButton(
              tooltip: offlineSyncEnabled ? 'إعادة محاولة الكل' : 'المزامنة معطلة مؤقتًا',
              icon: const Icon(Icons.refresh),
              onPressed: offlineSyncEnabled
                  ? () async {
                      await queue.retryAllConflicts();
                      await ref.read(syncEngineProvider).syncNow();
                    }
                  : () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('المزامنة معطلة مؤقتًا. ستبقى التعارضات محفوظة محليًا.'),
                        ),
                      );
                    },
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<SyncConflictItem>>(
        stream: queue.watchConflicts(),
        builder: (context, snapshot) {
          final conflicts = snapshot.data ?? const <SyncConflictItem>[];
          if (conflicts.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.cloud_done_outlined,
                title: 'كل شيء متزامن',
                message: 'لا توجد تعارضات تحتاج إلى مراجعة حاليًا.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: conflicts.length + (offlineSyncEnabled ? 0 : 1),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (!offlineSyncEnabled && index == 0) {
                return const StatusBanner(
                  icon: Icons.info_outline,
                  title: 'المزامنة معطلة مؤقتًا',
                  message:
                      'التعارضات محفوظة محليًا بأمان ولم يتم حذفها. ستتمكن من إعادة المحاولة فور إعادة تفعيل المزامنة.',
                );
              }
              final item = conflicts[offlineSyncEnabled ? index : index - 1];
              final card = Card(
                child: ListTile(
                  leading: const Icon(Icons.warning_amber),
                  title: Text(_itemTitle(item)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_itemSubtitle(item)),
                      const SizedBox(height: 6),
                      const StatusChip(status: AppStatus.conflict),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'إعادة المحاولة',
                        icon: const Icon(Icons.refresh),
                        onPressed: () async {
                          await queue.retryConflict(item.operationId);
                          await ref.read(syncEngineProvider).syncNow();
                        },
                      ),
                      IconButton(
                        tooltip: 'تجاهل',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _confirmDiscard(
                          context,
                          queue,
                          item.operationId,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('تفاصيل التعارض'),
                      content: Text(_safeSummary(item.payloadJson)),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('إغلاق'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              final isFirstItem = offlineSyncEnabled ? index == 0 : index == 1;
              return isFirstItem
                  ? TourTarget(
                      id: SyncTourIds.syncConflictsFirstItem,
                      child: card,
                    )
                  : card;
            },
          );
        },
      ),
    );
  }

  String _entityLabel(String value) => switch (value) {
    'student' => 'تعديل تلميذ',
    'attendance' => 'حضور',
    'follow_up' => 'متابعة',
    'servant' => 'بيانات خادم',
    'service' => 'إعدادات الخدمة',
    'reporting_period' => 'فترة تقرير',
    'meeting' => 'اجتماع',
    _ => value,
  };

  String _safeSummary(String payloadJson) {
    final payload = jsonDecode(payloadJson) as Map<String, dynamic>;
    final keys = payload.keys.where(
      (key) => !{
        'phone',
        'birth_date',
        'work_study',
        'notes',
        'student_response',
        'parent_response',
        'absence_reason',
        'action_required',
      }.contains(key),
    );
    return keys.map((key) => '$key: ${payload[key]}').join('\n');
  }

  String _itemTitle(SyncConflictItem item) {
    if (item.operationType == 'register_service_student_v2') {
      try {
        final decoded = jsonDecode(item.payloadJson);
        if (decoded is Map<String, dynamic>) {
          final name = decoded['p_name']?.toString().trim();
          if (name != null && name.isNotEmpty) return name;
        }
      } catch (_) {}
    }
    return _entityLabel(item.entityType);
  }

  String _itemSubtitle(SyncConflictItem item) {
    final date = item.createdAt.toIso8601String().split('T').first;
    final statusMessage = item.statusMessage;
    if (statusMessage != null) return '$statusMessage • $date';
    if (item.operationType == 'register_service_student_v2') {
      return 'تحتاج مراجعة (تشابه محتمل أو تغير بيانات المرشح) • $date';
    }
    return '${item.operationType} • $date';
  }

  Future<void> _confirmDiscard(
    BuildContext context,
    SyncQueueRepository queue,
    String operationId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد التجاهل'),
          content: const Text(
            'هل أنت متأكد من تجاهل هذه العملية؟ لن يتم إرسالها عند المزامنة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('تجاهل'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await queue.markDone(operationId);
    }
  }
}
