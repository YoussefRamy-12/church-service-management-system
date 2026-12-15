import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/ui/app_ui.dart';
import '../../../app/ui/components/status_chip.dart';
import '../../../core/config/config_provider.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/network/network_error_formatter.dart';
import '../../../core/tour/tour.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../service/presentation/service_providers.dart';
import '../../students/presentation/student_providers.dart';
import '../../students/domain/entities/sensitive_student_data.dart';
import '../data/csv_export_repository.dart';
import 'tours/export_tours.dart';

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({
    super.key,
    required this.serviceId,
    this.classId,
    this.graduationOnly = false,
  });
  final String serviceId;
  final String? classId;
  final bool graduationOnly;
  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  String scope = 'service';
  late bool graduationOnly = widget.graduationOnly;
  String? stageId;
  String? selectedClassId;
  Set<String> selectedStudentIds = {};
  bool exporting = false;
  bool _exportCompleted = false;
  bool loading = true;
  bool denied = false;
  List<dynamic> stages = [];
  List<dynamic> classes = [];
  List<dynamic> students = [];
  String role = '';
  Set<String> selectedColumns = CsvExportRepository.columns
      .map((c) => c.id)
      .toSet();

  @override
  void initState() {
    super.initState();
    selectedClassId = widget.classId;
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final profile = await ref.read(currentServantProfileProvider.future);
    final isSuperAdmin = ref.read(isSuperAdminProvider);
    role = isSuperAdmin ? 'system_admin' : profile?.role ?? '';
    if (role == 'class_leader') {
      if (!mounted) return;
      setState(() {
        denied = true;
        loading = false;
      });
      return;
    }
    final offlineEnabled = ref.read(offlineSyncEnabledProvider);
    final allStages = await ref
        .read(serviceRepositoryProvider)
        .getStages(widget.serviceId);
    final allClasses = <dynamic>[];
    for (final stage in allStages) {
      allClasses.addAll(
        await ref.read(serviceRepositoryProvider).getClasses(stage.id),
      );
    }
    final List<dynamic> loadedStudents;
    if (offlineEnabled) {
      final db = ref.read(appDatabaseProvider);
      loadedStudents = await (db.select(
        db.cachedStudents,
      )..where((t) => t.serviceId.equals(widget.serviceId))).get();
    } else {
      loadedStudents = await ref
          .read(studentRepositoryProvider)
          .watchStudentsForService(widget.serviceId)
          .first;
    }
    if (!mounted) return;
    role = isSuperAdmin ? 'system_admin' : profile?.role ?? '';
    if (role == 'class_leader' || role == 'class_servant') {
      scope = 'class';
      selectedClassId = profile?.classId;
      stageId = null;
    } else if (role == 'stage_leader') {
      scope = 'stage';
      stageId = profile?.stageId;
      selectedClassId = null;
    }
    final allowedStageId = role == 'stage_leader' ? profile?.stageId : null;
    stages = allowedStageId == null
        ? allStages
        : allStages.where((item) => item.id == allowedStageId).toList();
    classes = allowedStageId == null
        ? allClasses
        : allClasses.where((item) => item.stageId == allowedStageId).toList();
    students = loadedStudents
        .where(
          (item) =>
              item.currentClassId != null &&
              classes.any((c) => c.id == item.currentClassId),
        )
        .toList();
    setState(() => loading = false);
  }

  List<dynamic> get visibleClasses {
    if (stageId == null) return classes;
    return classes.where((item) => item.stageId == stageId).toList();
  }

  List<dynamic> get visibleStudents {
    if (selectedClassId == null) return const [];
    return students
        .where((item) => item.currentClassId == selectedClassId)
        .toList();
  }

  Future<void> _export() async {
    if ((scope == 'class' || scope == 'students') && selectedClassId == null) {
      return;
    }
    if (scope == 'students' && selectedStudentIds.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          graduationOnly ? 'تأكيد تصدير بيانات التخرج' : 'مراجعة التصدير',
        ),
        content: Text(
          'النطاق: ${scope == 'service'
              ? 'الخدمة بالكامل'
              : scope == 'stage'
              ? 'مرحلة'
              : scope == 'class'
              ? 'فصل'
              : 'تلاميذ محددون'}\nسيتم إنشاء ملف Excel بالأعمدة المحددة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد وإنشاء الملف'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      exporting = true;
      _exportCompleted = false;
    });
    try {
      final offlineEnabled = ref.read(offlineSyncEnabledProvider);
      String? effectiveStage = stageId;
      String? effectiveClass = selectedClassId;
      if (role == 'class_leader' || role == 'class_servant') {
        effectiveClass = selectedClassId;
        effectiveStage = null;
      } else if (role == 'stage_leader') {
        effectiveStage = stageId;
        effectiveClass = scope == 'class' || scope == 'students'
            ? selectedClassId
            : null;
      }

      final exportCandidates = students.where((student) {
        if (scope == 'students' && !selectedStudentIds.contains(student.id)) {
          return false;
        }
        if ((scope == 'class' || scope == 'students') &&
            effectiveClass != null &&
            student.currentClassId != effectiveClass) {
          return false;
        }
        if (scope == 'stage' &&
            effectiveStage != null &&
            !classes.any(
              (item) =>
                  item.id == student.currentClassId &&
                  item.stageId == effectiveStage,
            )) {
          return false;
        }
        return true;
      }).toList();
      final sensitiveEntries = await Future.wait(
        exportCandidates.map(
          (student) async => MapEntry(
            student.id as String,
            await ref
                .read(studentRepositoryProvider)
                .getSensitiveData(student.id as String),
          ),
        ),
      );
      final sensitiveData = <String, SensitiveStudentData?>{
        for (final entry in sensitiveEntries) entry.key: entry.value,
      };

      if (offlineEnabled) {
        final repository = CsvExportRepository(ref.read(appDatabaseProvider));
        await repository.exportStudents(
          serviceId: widget.serviceId,
          stageId: scope == 'stage' ? effectiveStage : null,
          classId: scope == 'class' || scope == 'students'
              ? effectiveClass
              : null,
          studentIds: scope == 'students' ? selectedStudentIds : null,
          graduationOnly: graduationOnly,
          selectedColumns: selectedColumns,
          sensitiveData: sensitiveData,
        );
      } else {
        final repository = CsvExportRepository();
        await repository.exportStudentsFromData(
          serviceId: widget.serviceId,
          classes: classes,
          students: students,
          stageId: scope == 'stage' ? effectiveStage : null,
          classId: scope == 'class' || scope == 'students'
              ? effectiveClass
              : null,
          studentIds: scope == 'students' ? selectedStudentIds : null,
          graduationOnly: graduationOnly,
          selectedColumns: selectedColumns,
          sensitiveData: sensitiveData,
        );
      }
      if (!mounted) return;
      setState(() => _exportCompleted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء ملف Excel بنجاح.')),
      );
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر إنشاء الملف: ${NetworkErrorFormatter.format(error)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Widget _buildExportButton() {
    return TourTarget(
      id: ExportTourIds.actionButton,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: exporting ? null : _export,
          icon: exporting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.download_rounded),
          label: Text(exporting ? 'جاري التصدير...' : 'تصدير Excel'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (denied) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'لا تملك صلاحية الوصول',
          message: 'لا يملك أمين الفصل صلاحية تصدير البيانات.',
        ),
      );
    }
    final canChooseService =
        role == 'system_admin' ||
        role == 'overall_leader' ||
        role == 'overall_helper';
    final scopeItems = <DropdownMenuItem<String>>[
      if (canChooseService)
        const DropdownMenuItem(value: 'service', child: Text('الخدمة بالكامل')),
      if (role == 'system_admin' ||
          role == 'overall_leader' ||
          role == 'overall_helper' ||
          role == 'stage_leader')
        const DropdownMenuItem(value: 'stage', child: Text('مرحلة')),
      const DropdownMenuItem(value: 'class', child: Text('فصل')),
      const DropdownMenuItem(value: 'students', child: Text('تلاميذ محددون')),
    ];
    final isMobile = MediaQuery.sizeOf(context).width < 650;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.graduationOnly ? 'تصدير بيانات التخرج' : 'التصدير'),
      ),
      bottomNavigationBar: isMobile
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _buildExportButton(),
              ),
            )
          : null,
      body: AppContent(
        maxWidth: 760,
        child: ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(5000),
          padding: EdgeInsets.fromLTRB(16, 20, 16, isMobile ? 104 : 24),
          children: [
            if (exporting)
              const StatusChip(
                status: AppStatus.pending,
                label: 'جارٍ تجهيز ملف Excel',
              ),
            if (_exportCompleted)
              const StatusChip(
                status: AppStatus.synced,
                label: 'تم إنشاء ملف Excel بنجاح',
              ),
            if (exporting || _exportCompleted) const SizedBox(height: 12),
            TourTarget(
              id: ExportTourIds.scopeSelector,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: scope,
                decoration: const InputDecoration(labelText: 'النطاق'),
                items: scopeItems,
                onChanged: (value) => setState(() {
                  scope = value!;
                  selectedStudentIds = {};
                }),
              ),
            ),
            if (scope == 'stage') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: stageId,
                decoration: const InputDecoration(labelText: 'المرحلة'),
                items: stages
                    .map(
                      (stage) => DropdownMenuItem(
                        value: stage.id as String,
                        child: Text(stage.name as String),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() {
                  stageId = value;
                  selectedClassId = null;
                  selectedStudentIds = {};
                }),
              ),
            ],
            if (scope == 'class' || scope == 'students') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue:
                    visibleClasses.any((item) => item.id == selectedClassId)
                    ? selectedClassId
                    : null,
                decoration: const InputDecoration(labelText: 'الفصل'),
                items: visibleClasses
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id as String,
                        child: Text(item.name as String),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() {
                  selectedClassId = value;
                  selectedStudentIds = {};
                }),
              ),
            ],
            if (scope == 'students') ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(
                          'حدد التلاميذ المراد تصديرهم',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final student in visibleStudents)
                        CheckboxListTile(
                          value: selectedStudentIds.contains(student.id),
                          title: Text(student.name as String),
                          subtitle: Text(student.grade as String? ?? ''),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              selectedStudentIds.add(student.id as String);
                            } else {
                              selectedStudentIds.remove(student.id as String);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (!widget.graduationOnly)
              Card(
                child: SwitchListTile(
                  title: const Text('تصدير بيانات التخرج فقط'),
                  subtitle: const Text(
                    'بدون الحضور أو المتابعة أو البيانات الحساسة.',
                  ),
                  value: graduationOnly,
                  onChanged: (value) => setState(() {
                    graduationOnly = value;
                    if (value) {
                      selectedColumns = CsvExportRepository.graduationColumns
                          .toSet();
                    } else {
                      selectedColumns = CsvExportRepository.columns
                          .map((c) => c.id)
                          .toSet();
                    }
                  }),
                ),
              ),
            const SizedBox(height: 14),
            TourTarget(
              id: ExportTourIds.options,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 28),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الأعمدة المصدّرة',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                child: Column(
                  children: [
                    for (final column in CsvExportRepository.columns.where(
                      (column) =>
                          !graduationOnly ||
                          CsvExportRepository.graduationColumns.contains(column.id),
                    ))
                      CheckboxListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        title: Text(column.label),
                        value: selectedColumns.contains(column.id),
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            selectedColumns.add(column.id);
                          } else {
                            selectedColumns.remove(column.id);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (!isMobile) _buildExportButton(),
          ],
        ),
      ),
    );
  }
}
