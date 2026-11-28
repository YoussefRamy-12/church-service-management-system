import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_providers.dart';
import 'sync_queue_repository.dart';

/// Displays queued sync operations marked as `conflict` (needs attention),
/// including `register_service_student_v2` ops rejected for duplicate review.
class NeedsAttentionPage extends ConsumerWidget {
  const NeedsAttentionPage({super.key});

  String _extractStudentName(String payloadJson) {
    try {
      final decoded = jsonDecode(payloadJson);
      if (decoded is Map<String, dynamic>) {
        final name = decoded['p_name'] ?? decoded['name'];
        if (name != null && name.toString().trim().isNotEmpty) {
          return name.toString().trim();
        }
      }
    } catch (_) {}
    return 'عملية مزامنة';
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(syncQueueRepositoryProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عمليات تحتاج انتباه')),
        body: StreamBuilder<List<SyncConflictItem>>(
          stream: queue.watchConflicts(),
          builder: (context, snapshot) {
            final items = snapshot.data ?? const <SyncConflictItem>[];
            if (items.isEmpty) {
              return const Center(
                child: Text('لا توجد عمليات تحتاج انتباه حاليًا.'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                final studentName = _extractStudentName(item.operation.payloadJson);
                final reason = item.lastError?.trim().isNotEmpty == true
                    ? item.lastError!
                    : 'تعارض أثناء المزامنة';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          studentName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(reason),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            OutlinedButton(
                              onPressed: () =>
                                  queue.retryConflict(item.operation.operationId),
                              child: const Text('إعادة المحاولة'),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () => _confirmDiscard(
                                context,
                                queue,
                                item.operation.operationId,
                              ),
                              child: const Text('تجاهل'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
