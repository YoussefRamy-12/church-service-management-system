// ignore_for_file: prefer_interpolation_to_compose_strings

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'student_providers.dart';
import '../../../app/ui/app_ui.dart';
import '../../../core/tour/tour.dart';
import 'tours/students_tours.dart';
import '../../attendance/presentation/meeting_picker_page.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/entities/student.dart';
import 'student_details_page.dart';
import 'add_student_page.dart';
import 'import_students_excel_page.dart';
import 'student_points_cards_export.dart';

class ClassStudentsPage extends ConsumerStatefulWidget {
  const ClassStudentsPage({
    super.key,
    required this.classId,
    required this.className,
    required this.serviceId,
  });

  final String classId;
  final String className;
  final String serviceId;

  @override
  ConsumerState<ClassStudentsPage> createState() => _ClassStudentsPageState();
}

class _ClassStudentsPageState extends ConsumerState<ClassStudentsPage> {
  String query = '';
  String statusFilter = 'all';
  bool _downloadingClassCards = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        await ref
            .read(studentRepositoryProvider)
            .refreshStudents(widget.classId);
      } catch (_) {
        /* Keep showing the local offline cache. */
      }
    });
  }

  Future<void> _exportPointsCards() async {
    final exporter = ref.read(studentPointsCardsExportCallbackProvider);
    if (exporter == null) return;
    await exporter(
      context: context,
      serviceId: widget.serviceId,
      classId: widget.classId,
      className: widget.className,
      singleStudent: false,
    );
  }

  Future<void> _downloadClassCards(List<Student> students) async {
    if (students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد طلاب في هذا الفصل لإنشاء بطاقات لهم.'),
        ),
      );
      return;
    }
    setState(() => _downloadingClassCards = true);
    try {
      final pdfService = ref.read(studentQrPdfServiceProvider);
      final pdfBytes = await pdfService.generateClassCardsPdf(
        students: students,
        className: widget.className,
      );
      pdfService.downloadPdf(
        bytes: pdfBytes,
        filename:
            'class_qr_cards_${widget.classId.substring(0, widget.classId.length > 8 ? 8 : widget.classId.length)}.pdf',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تنزيل بطاقات ${students.length} طالب بنجاح.'),
          ),
        );
      }
    } catch (e) {
      debugPrint('Presentation operation failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إتمام العملية. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingClassCards = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stream = ref
        .watch(studentRepositoryProvider)
        .watchStudentsForClass(widget.classId);
    final profile = ref.watch(currentServantProfileProvider).value;
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final tourRole = profile?.role ?? (isSuperAdmin ? 'super_admin' : 'authenticated');

    return TourScreenHost(
      tour: StudentsTours.classStudentsTour(),
      role: tourRole,
      mode: TourLaunchMode.prompt,
      child: Scaffold(
      key: const Key('students_class_page'),
      appBar: AppBar(
        title: TourTarget(
          id: 'class_students_header',
          child: Text(widget.className),
        ),
        actions: [
          IconButton(
            key: const Key('import_students_excel'),
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'استيراد الطلاب من Excel',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ImportStudentsExcelPage(
                  serviceId: widget.serviceId,
                  initialClassId: widget.classId,
                  initialClassName: widget.className,
                ),
              ),
            ),
          ),
          TourTarget(
            id: 'class_students_qr_export',
            child: IconButton(
              key: const Key('download_class_qr_cards'),
            icon: _downloadingClassCards
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.qr_code_2_rounded),
            tooltip: 'تحميل بطاقات QR للفصل',
            onPressed: _downloadingClassCards
                ? null
                : () async {
                    try {
                      // Use the same repository as the visible class list.
                      // In online mode, the local cache may be empty even when
                      // Supabase has students; in offline-first mode this reads
                      // the local stream that powers the page.
                      final currentStudents = await ref
                          .read(studentRepositoryProvider)
                          .watchStudentsForClass(widget.classId)
                          .first;
                      if (!context.mounted) return;
                      await _downloadClassCards(currentStudents);
                    } catch (error) {
                      debugPrint('Presentation operation failed: $error');
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تعذر إتمام العملية. حاول مرة أخرى.'),
                        ),
                      );
                    }
                  },
            ),
          ),
          IconButton(
            key: const Key('export_points_cards_class'),
            icon: const Icon(Icons.stars_rounded),
            tooltip: 'تصدير بطاقات النقاط',
            onPressed: _exportPointsCards,
          ),
          IconButton(
            key: const Key('attendance_open'),
            icon: const Icon(Icons.fact_check),
            tooltip: 'الحضور',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => MeetingPickerPage(
                  serviceId: widget.serviceId,
                  classId: widget.classId,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'مزامنة',
            onPressed: () => ref
                .read(studentRepositoryProvider)
                .refreshStudents(widget.classId),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        key: const Key('student_add'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<bool>(
            builder: (_) => AddStudentPage(
              serviceId: widget.serviceId,
              initialClassId: widget.classId,
              className: widget.className,
            ),
          ),
        ),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('إضافة تلميذ'),
      ),
      body: AppContent(
        maxWidth: 900,
        child: StreamBuilder(
          stream: stream,
          builder: (context, snapshot) {
            final rows = snapshot.data ?? const [];
            if (snapshot.connectionState == ConnectionState.waiting &&
                rows.isEmpty) {
              return const LoadingView(message: 'جاري تحميل التلاميذ...');
            }
            if (snapshot.hasError && rows.isEmpty) {
              return EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'تعذر تحميل التلاميذ',
                message: 'تحقق من الاتصال أو حاول مجددًا.',
                action: OutlinedButton.icon(
                  onPressed: () => ref
                      .read(studentRepositoryProvider)
                      .refreshStudents(widget.classId),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              );
            }
            if (rows.isEmpty) {
              return const EmptyState(
                icon: Icons.school_outlined,
                title: 'لا يوجد تلاميذ في هذا الفصل',
                message: 'يمكنك تحديث البيانات عند توفر اتصال.',
              );
            }

            final statusRows = rows
                .where(
                  (student) => switch (statusFilter) {
                    'pending' => student.isPending,
                    'approved' => student.isApproved,
                    _ => true,
                  },
                )
                .toList();
            final filteredRows = statusRows
                .where(
                  (student) =>
                      student.name.toLowerCase().contains(query.toLowerCase()),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: TourTarget(
                    id: 'class_students_search',
                    child: TextField(
                      key: const Key('student_search'),
                      onChanged: (value) => setState(() => query = value.trim()),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        labelText: 'بحث باسم التلميذ',
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: () => setState(() => query = ''),
                                icon: const Icon(Icons.clear),
                              ),
                      ),
                    ),
                  ),
                ),
                ScrollableChipRow(
                  padding: const EdgeInsetsDirectional.only(
                    start: 16,
                    end: 16,
                    bottom: 8,
                  ),
                  child: Row(
                    children: [
                      _filterChip('all', 'الكل', rows.length),
                      const SizedBox(width: 8),
                      _filterChip(
                        'pending',
                        'بانتظار الاعتماد',
                        rows.where((student) => student.isPending).length,
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        'approved',
                        'معتمد',
                        rows.where((student) => student.isApproved).length,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '${filteredRows.length} تلميذ',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
                Expanded(
                  child: filteredRows.isEmpty
                      ? const EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'لا توجد نتائج',
                          message: 'جرّب اسمًا مختلفًا.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredRows.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final student = filteredRows[index];
                            final tile = ListTile(
                              key: Key('student_item_' + student.id),
                              leading: CircleAvatar(
                                child: Text(student.name.characters.first),
                              ),
                              title: Text(student.name),
                              subtitle: Text(
                                student.isPending
                                    ? 'في انتظار الاعتماد'
                                    : (student.school ?? 'بدون مدرسة مسجلة'),
                              ),
                              trailing: student.isPending
                                  ? const Chip(
                                      avatar: Icon(
                                        Icons.hourglass_top_rounded,
                                        size: 16,
                                      ),
                                      label: Text('معلق'),
                                    )
                                  : const Icon(Icons.chevron_left),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      StudentDetailsPage(student: student),
                                ),
                              ),
                            );
                            if (index == 0) {
                              return TourTarget(
                                id: 'class_students_first_row',
                                child: tile,
                              );
                            }
                            return tile;
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    ));
  }

  Widget _filterChip(String value, String label, int count) => ChoiceChip(
    key: Key('student_filter_$value'),
    selected: statusFilter == value,
    label: Text('$label ($count)'),
    onSelected: (_) => setState(() => statusFilter = value),
  );
}
