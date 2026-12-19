// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../app/ui/app_ui.dart';
import '../../../app/ui/components/status_chip.dart';
import '../../../core/utils/file_download_helper.dart';
import '../../../core/tour/tour.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../service/domain/entities/service_class.dart';
import '../../service/domain/entities/stage.dart';
import '../../service/presentation/service_providers.dart';
import '../domain/entities/student.dart';
import '../domain/entities/student_candidate.dart';
import '../services/excel_student_import_service.dart';
import 'add_student_page.dart';
import '../domain/entities/student_import_registration.dart';
import 'student_providers.dart';
import 'tours/students_tours.dart';

class ImportStudentsExcelPage extends ConsumerStatefulWidget {
  const ImportStudentsExcelPage({
    super.key,
    required this.serviceId,
    this.initialClassId,
    this.initialClassName,
  });

  final String serviceId;
  final String? initialClassId;
  final String? initialClassName;

  @override
  ConsumerState<ImportStudentsExcelPage> createState() =>
      _ImportStudentsExcelPageState();
}

class _ImportStudentsExcelPageState
    extends ConsumerState<ImportStudentsExcelPage> {
  // Structure & Authorization State
  bool _loadingStructure = true;
  List<Stage> _stages = [];
  Map<String, List<ServiceClass>> _stageClasses = {};
  List<String> _studyYears = [];
  String? _selectedStudyYear;
  String? _selectedStageId;
  String? _selectedClassId;
  bool _isClassLocked = false;
  String? _lockedClassLabel;
  final String _importRunId = const Uuid().v4();

  // File & Parsing State
  PlatformFile? _pickedFile;
  String _fileName = '';
  int _fileSizeBytes = 0;
  bool _parsingFile = false;
  ExcelParseResult? _parseResult;
  // Import Execution State
  bool _importing = false;
  ExcelV2MatchClassification? _matchClassification;
  final Map<int, StudentRegistrationDecision> _decisions = {};
  final Map<int, String> _candidateIds = {};
  final Set<int> _skipped = {};
  final Map<int, String> _messages = {};
  final Map<int, String> _outcomes = {};
  final Map<int, String> _membershipStatuses = {};
  final Map<int, String?> _effectiveClassIds = {};

  final Map<int, String> _lookupErrors = {};
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _loadStructure();
  }

  Future<void> _loadStructure() async {
    setState(() => _loadingStructure = true);
    final serviceRepo = ref.read(serviceRepositoryProvider);

    try {
      await serviceRepo.refreshStages(widget.serviceId);
      await serviceRepo.refreshReportingPeriods(widget.serviceId);
    } catch (_) {}

    final stages = await serviceRepo.getStages(widget.serviceId);
    final Map<String, List<ServiceClass>> stageClasses = {};
    for (final s in stages) {
      try {
        await serviceRepo.refreshClasses(s.id);
      } catch (_) {}
      stageClasses[s.id] = await serviceRepo.getClasses(s.id);
    }

    final periods = await serviceRepo.getReportingPeriods(widget.serviceId);
    final List<String> years = periods.map((p) => p.name).toList();
    if (years.isEmpty) {
      final now = DateTime.now();
      years.add('سنة الخدمة ${now.year} - ${now.year + 1}');
    }

    // Role scope
    final profile = await ref.read(currentServantProfileProvider.future);
    final isScoped =
        (profile?.role == 'class_servant' ||
        profile?.role == 'class_leader' ||
        profile?.role == 'overall_leader ' && profile?.classId != null);

    String? preselectedStageId;
    String? preselectedClassId =
        widget.initialClassId ?? (isScoped ? profile?.classId : null);
    String? lockedLabel = widget.initialClassName;

    if (preselectedClassId != null) {
      for (final s in stages) {
        final classes = stageClasses[s.id] ?? [];
        for (final c in classes) {
          if (c.id == preselectedClassId) {
            preselectedStageId = s.id;
            lockedLabel ??= '${s.name} • ${c.name}';
            break;
          }
        }
      }
    } else if (stages.isNotEmpty) {
      preselectedStageId = stages.first.id;
      final firstClasses = stageClasses[preselectedStageId] ?? [];
      if (firstClasses.isNotEmpty) {
        preselectedClassId = firstClasses.first.id;
      }
    }

    if (mounted) {
      setState(() {
        _stages = stages;
        _stageClasses = stageClasses;
        _studyYears = years;
        _selectedStudyYear = years.first;
        _selectedStageId = preselectedStageId;
        _selectedClassId = preselectedClassId;
        _isClassLocked = isScoped;
        _lockedClassLabel = lockedLabel;
        _loadingStructure = false;
      });
    }
  }

  Future<void> _pickAndParseFile() async {
    try {
      final files = await FilePickerPlatform.instance.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );

      if (files.isEmpty) return;

      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('الملف المحدد فارغ أو تعذر قراءته.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
        return;
      }

      setState(() {
        _pickedFile = file;
        _fileName = file.name;
        _fileSizeBytes = bytes.length;
        _parsingFile = true;
        _matchClassification = null;
        _decisions.clear(); _candidateIds.clear(); _skipped.clear();
        _messages.clear(); _outcomes.clear(); _membershipStatuses.clear();
        _effectiveClassIds.clear(); _lookupErrors.clear(); _finished = false;
      });

      // Duplicate detection is scoped to the destination class. Destructive
      // replacement mode is disabled because its legacy id contract is unsafe.
      final existing = _selectedClassId == null
          ? <Student>[]
          : await ref
                .read(studentRepositoryProvider)
                .watchStudentsForClass(_selectedClassId!)
                .first;

      final allStages = _stages;
      final allClasses = _stageClasses.values.expand((c) => c).toList();
      final selectedStage = _stages
          .where((s) => s.id == _selectedStageId)
          .firstOrNull;

      final importService = ref.read(excelStudentImportServiceProvider);
      final parseResult = importService.parseExcelBytes(
        bytes: bytes,
        existingStudents: existing,
        defaultClassId: _selectedClassId,
        defaultStageId: _selectedStageId,
        defaultGrade: selectedStage?.name,
        availableClasses: allClasses,
        availableStages: allStages,
      );

      if (mounted) {
        setState(() {
          _parseResult = parseResult;
          _parsingFile = false;
        });
      }
    } catch (e) {
      debugPrint('Presentation operation failed: $e');
      if (mounted) {
        setState(() => _parsingFile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر إتمام العملية. حاول مرة أخرى.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  void _downloadErrorReport() {
    if (_parseResult == null) return;
    final importService = ref.read(excelStudentImportServiceProvider);
    final errorRows = <ParsedStudentRow>[];
    for (final row in _parseResult!.rows) {
      final outcome = _outcomes[row.rowNumber];
      final isSuccessfullyRegistered = outcome == 'created' || outcome == 'linked';
      final reason = (isSuccessfullyRegistered ? null : _messages[row.rowNumber]) ??
          _lookupErrors[row.rowNumber] ??
          (_skipped.contains(row.rowNumber) ? 'تم تخطي الصف بقرار المستخدم.' : null) ??
          (_matchClassification?.alreadyInService.any((x) => x.row.rowNumber == row.rowNumber) == true
              ? 'الطالب مسجل بالفعل في هذه الخدمة.' : null) ??
          (_matchClassification?.needsDecision.any((x) => x.row.rowNumber == row.rowNumber) == true &&
                  !_decisions.containsKey(row.rowNumber)
              ? 'في انتظار قرار مسؤول الخدمة.' : null);
      if (!row.isValid || reason != null) {
        errorRows.add(ParsedStudentRow(
          rowNumber: row.rowNumber, name: row.name, birthDate: row.birthDate,
          enrollmentDate: row.enrollmentDate, phone: row.phone, school: row.school,
          grade: row.grade, classId: row.classId, className: row.className,
          isDeacon: row.isDeacon, photoPath: row.photoPath, generalNotes: row.generalNotes,
          sensitiveData: row.sensitiveData,
          errors: [...row.errors, if (reason != null) reason],
          isDuplicate: row.isDuplicate, duplicateReason: row.duplicateReason,
        ));
      }
    }
    final bytes = importService.generateErrorReportExcel(errorRows);
    FileDownloadHelper.downloadBytes(
      bytes: bytes,
      filename: 'import_errors_report.xlsx',
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  Future<void> _executeImport() async {
    if (_parseResult == null || _selectedClassId == null || _importing) return;
    if (_matchClassification == null) {
      setState(() => _importing = true);
      try {
        final result = await ref.read(excelStudentImportServiceProvider).classifyCandidateMatchesV2(
          validRows: _parseResult!.validRows,
          serviceId: widget.serviceId,
          findCandidates: ref.read(findStudentCandidatesV2Provider),
          maxConcurrent: 5,
        );
        if (!mounted) return;
        setState(() {
          _matchClassification = result;
          _lookupErrors.addAll(result.lookupFailures);
          for (final row in result.readyToCreate) {
            _decisions[row.rowNumber] = StudentRegistrationDecision.createNew;
          }
          _importing = false;
        });
      } catch (error) {
        if (mounted) setState(() => _importing = false);
        debugPrint('Candidate lookup failed: $error');
      }
      return;
    }
    final byNumber = {for (final row in _parseResult!.rows) row.rowNumber: row};
    final numbers = _decisions.keys.where((n) => !_skipped.contains(n) && !const {'created', 'linked', 'review', 'pending'}.contains(_outcomes[n])).toList()..sort();
    if (numbers.isEmpty) { setState(() => _finished = true); return; }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الاستيراد'),
        content: Text('سيتم تنفيذ ' + numbers.length.toString() + ' قرارًا محددًا فقط. الصفوف المنتظرة لن تُعالج.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _importing = true);
    final register = ref.read(registerServiceStudentV3Provider);
    final sensitive = ref.read(upsertStudentSensitiveDataProvider);
    for (final number in numbers) {
      final row = byNumber[number]!;
      final decision = _decisions[number]!;
      try {
        if (row.birthDate == null || (row.grade ?? '').trim().isEmpty) {
          _outcomes[number] = 'validation';
          _messages[number] = 'تاريخ الميلاد والمرحلة الدراسية مطلوبان.';
          continue;
        }
        final key = studentImportIdempotencyKey(
          importRunId: _importRunId, rowNumber: number,
          decision: decision.wireValue, existingStudentId: _candidateIds[number],
        );
        final result = await register(
          serviceId: widget.serviceId, decision: decision,
          existingStudentId: _candidateIds[number], name: row.name,
          birthDate: row.birthDate!, phone: row.phone, school: row.school,
          grade: row.grade!, isDeacon: row.isDeacon, photoPath: row.photoPath,
          enrollmentDate: row.enrollmentDate ?? DateTime.now(),
          status: 'active', classId: _selectedClassId!, proposedClassId: null,
          notes: row.generalNotes, idempotencyKey: key, importRunId: _importRunId,
        );
        _membershipStatuses[number] = result.membershipStatus.name;
        _effectiveClassIds[number] = result.effectiveClassId;
        _outcomes[number] = switch (result.outcome) {
          StudentImportOutcome.createdNew => result.membershipStatus == StudentImportMembershipStatus.pending ? 'pending' : 'created',
          StudentImportOutcome.linkedExisting => result.membershipStatus == StudentImportMembershipStatus.pending ? 'pending' : 'linked',
          StudentImportOutcome.sentForReview => 'review',
          StudentImportOutcome.unknown => 'technical',
        };
        _messages[number] = result.membershipStatus == StudentImportMembershipStatus.pending
            ? 'تم التسجيل، لكن العضوية بانتظار الاعتماد وليست نشطة في الفصل.'
            : switch (result.outcome) {
                StudentImportOutcome.createdNew => 'تم إنشاء الطالب وتسجيله في الفصل.',
                StudentImportOutcome.linkedExisting => 'تم ربط الطالب الموجود بالخدمة والفصل.',
                StudentImportOutcome.sentForReview => 'تم إرسال طلب التسجيل للمراجعة.',
                StudentImportOutcome.unknown => 'استلم النظام نتيجة غير معروفة.',
              };
        if (result.outcome == StudentImportOutcome.createdNew && result.studentId != null &&
            row.sensitiveData.values.any((v) => v != null && v.toString().trim().isNotEmpty)) {
          try { await sensitive(result.studentId!, row.sensitiveData); }
          catch (error) {
            _outcomes[number] = 'partial';
            _messages[number] = 'تم تسجيل الطالب لكن تعذر حفظ البيانات الحساسة. أعد محاولة حفظ البيانات.';
            debugPrint('Sensitive data failed for row $number: $error');
          }
        }
      } on StudentImportRegistrationException catch (error) {
        _outcomes[number] = 'technical'; _messages[number] = error.arabicMessage;
      } catch (error) {
        _outcomes[number] = 'technical';
        _messages[number] = 'حدث خطأ تقني أثناء تسجيل الصف. يمكنك إعادة المحاولة.';
        debugPrint('Import row $number failed: $error');
      }
    }
    if (mounted) setState(() { _importing = false; _finished = true; });
  }

  Widget _buildDecisionList() {
    final classification = _matchClassification!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _buildSectionHeader('قرارات المطابقة', Icons.fact_check_outlined),
      ...classification.needsDecision.map((item) => Card(
        child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الصف ' + item.row.rowNumber.toString() + ': ' + item.row.name,
              style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('الفصل: ' + (item.row.className ?? 'الفصل المحدد') + ' • المرحلة: ' + (item.row.grade ?? '—')),
            Text('المدرسة: ' + (item.row.school ?? '—') + ' • شماس: ' + (item.row.isDeacon ? 'نعم' : 'لا')),
            Text('تاريخ الالتحاق: ' + (item.row.enrollmentDate?.toIso8601String().split('T').first ?? 'اليوم')),
            if (item.row.generalNotes != null && item.row.generalNotes!.trim().isNotEmpty) Text('ملاحظات: ' + item.row.generalNotes!),
            Text('تاريخ الميلاد: ' + (item.row.birthDate?.toIso8601String().split('T').first ?? '—') + ' • الهاتف: ' + (item.row.phone ?? '—')),
            ...item.candidates.map((candidate) {
              final similarity = candidate.nameSimilarity <= 1
                  ? (candidate.nameSimilarity * 100).round() : candidate.nameSimilarity.round();
              return Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(alignment: WrapAlignment.spaceBetween, children: [
                    Text(candidate.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Chip(label: Text(candidate.matchStrength == 'strong' ? 'قوي' : 'محتمل')),
                  ]),
                  Text('العمر: ' + (candidate.age?.toString() ?? '—') + ' • تشابه الاسم: ' + similarity.toString() + '%'),
                  Text('تاريخ الميلاد ' + (candidate.birthDateMatches ? 'مطابق' : 'غير مطابق') +
                    ' • الهاتف ' + (candidate.phoneMatches ? 'مطابق' : 'غير مطابق')),
                  if (candidate.phoneLast3 != null && candidate.phoneLast3!.isNotEmpty)
                    Text('آخر أرقام الهاتف: ***' + candidate.phoneLast3!),
                  SizedBox(width: double.infinity, child: FilledButton(
                    onPressed: _importing ? null : () => setState(() {
                      _decisions[item.row.rowNumber] = StudentRegistrationDecision.linkExisting;
                      _candidateIds[item.row.rowNumber] = candidate.studentId;
                      _skipped.remove(item.row.rowNumber);
                    }),
                    child: const Text('ربط بهذا الطالب بفصلنا'),
                  )),
                ],
              )));
            }),
            Wrap(spacing: 6, runSpacing: 6, children: [
              OutlinedButton(onPressed: _importing ? null : () => setState(() {
                _decisions[item.row.rowNumber] = StudentRegistrationDecision.createNew;
                _candidateIds.remove(item.row.rowNumber); _skipped.remove(item.row.rowNumber);
              }), child: const Text('ليس نفس الطالب - إنشاء طالب جديد')),
              if (item.candidates.any((c) => c.matchStrength == 'probable') || item.candidates.length > 1)
                OutlinedButton(onPressed: _importing ? null : () => setState(() {
                  _decisions[item.row.rowNumber] = StudentRegistrationDecision.sendForReview;
                  _candidateIds.remove(item.row.rowNumber); _skipped.remove(item.row.rowNumber);
                }), child: const Text('إرسال للمراجعة')),
              TextButton(onPressed: _importing ? null : () => setState(() {
                _skipped.add(item.row.rowNumber); _decisions.remove(item.row.rowNumber); _candidateIds.remove(item.row.rowNumber);
              }), child: const Text('تخطي هذا الصف')),
            ]),
            Text(_skipped.contains(item.row.rowNumber) ? 'تم تخطيه بقرار المستخدم' :
              _decisions.containsKey(item.row.rowNumber) ? 'القرار محفوظ وينتظر التأكيد' : 'في انتظار القرار'),
          ],
        )),
      )),
      ...classification.alreadyInService.map((item) => Card(child: ListTile(
        title: Text('الصف ' + item.row.rowNumber.toString() + ': ' + item.row.name),
        subtitle: Text('مسجل بالفعل في هذه الخدمة: ' + item.candidates.map((c) => c.displayName).join('، ')),
        trailing: const Chip(label: Text('مسجل بالفعل')),
      ))),
      ..._lookupErrors.entries.map((entry) {
        final row = _parseResult!.rows.firstWhere((r) => r.rowNumber == entry.key);
        return Card(child: ListTile(
          title: Text('الصف ' + entry.key.toString() + ': ' + row.name),
          subtitle: Text('فشل البحث: ' + entry.value),
          trailing: TextButton(onPressed: _importing ? null : () async {
            try {
              final candidates = await ref.read(findStudentCandidatesV2Provider)(
                serviceId: widget.serviceId, name: row.name, birthDate: row.birthDate, phone: row.phone);
              if (!mounted) return;
              setState(() {
                _lookupErrors.remove(entry.key);
                if (candidates.any((c) => c.alreadyInService)) {
                  // Keep the retry result visible in the classification list.
                  _matchClassification = ExcelV2MatchClassification(
                    readyToCreate: _matchClassification!.readyToCreate,
                    needsDecision: _matchClassification!.needsDecision,
                    alreadyInService: [..._matchClassification!.alreadyInService,
                      ExcelNeedsReviewRow(row: row, candidates: candidates.where((c) => c.alreadyInService).toList())],
                    lookupFailures: Map.of(_lookupErrors));
                } else if (candidates.any((c) => c.matchStrength == 'strong' || c.matchStrength == 'probable')) {
                  _matchClassification = ExcelV2MatchClassification(
                    readyToCreate: _matchClassification!.readyToCreate,
                    needsDecision: [..._matchClassification!.needsDecision,
                      ExcelNeedsReviewRow(row: row, candidates: candidates.where((c) => c.matchStrength == 'strong' || c.matchStrength == 'probable').toList())],
                    alreadyInService: _matchClassification!.alreadyInService,
                    lookupFailures: Map.of(_lookupErrors));
                } else {
                  _decisions[entry.key] = StudentRegistrationDecision.createNew;
                }
              });
            } catch (error) { if (mounted) setState(() => _lookupErrors[entry.key] = error.toString()); }
          }, child: const Text('إعادة البحث')),
        ));
      }),
    ]);
  }

  String _messageForRow(ParsedStudentRow row) {
    final parts = <String>[];
    final message = _messages[row.rowNumber];
    if (message != null) {
      parts.add(message);
    } else if (_lookupErrors[row.rowNumber] != null) {
      parts.add('تعذر البحث عن المطابقات: ' + _lookupErrors[row.rowNumber]!);
    } else if (_skipped.contains(row.rowNumber)) {
      parts.add('تم تخطي الصف بقرار المستخدم.');
    } else if (_matchClassification?.alreadyInService.any((x) => x.row.rowNumber == row.rowNumber) == true) {
      final item = _matchClassification!.alreadyInService.firstWhere((x) => x.row.rowNumber == row.rowNumber);
      parts.add('الطالب مسجل بالفعل في هذه الخدمة باسم: ' + item.candidates.map((c) => c.displayName).join('، '));
    } else if (_matchClassification?.needsDecision.any((x) => x.row.rowNumber == row.rowNumber) == true &&
        !_decisions.containsKey(row.rowNumber)) {
      parts.add('في انتظار قرار مسؤول الخدمة.');
    } else if (row.errors.isNotEmpty) {
      parts.add(row.errors.join(' • '));
    } else {
      parts.add(row.duplicateReason ?? '—');
    }
    final membershipStatus = _membershipStatuses[row.rowNumber];
    if (membershipStatus != null) {
      parts.add('حالة العضوية: ' + (membershipStatus == 'pending' ? 'بانتظار الاعتماد' : membershipStatus == 'active' ? 'نشطة' : 'غير محددة'));
    }
    final effectiveClassId = _effectiveClassIds[row.rowNumber];
    if (effectiveClassId != null) parts.add('الفصل الفعلي: ' + effectiveClassId);
    return parts.join(' • ');
  }

  Widget _buildResultSummary() {
    final rows = _parseResult!.rows;
    final counts = <String, int>{
      'تم إنشاء طالب جديد': _outcomes.values.where((v) => v == 'created').length,
      'تم ربط طالب موجود': _outcomes.values.where((v) => v == 'linked').length,
      'تم إرسالها للمراجعة': _outcomes.values.where((v) => v == 'review').length,
      'موجود بالفعل في الخدمة': _matchClassification?.alreadyInService.length ?? 0,
      'بانتظار الاعتماد': _outcomes.values.where((v) => v == 'pending').length,
      'أخطاء التحقق': rows.where((r) => !r.isValid).length,
      'تم التخطي بقرار المستخدم': _skipped.length,
      'في انتظار القرار': _matchClassification?.needsDecision.where((x) => !_decisions.containsKey(x.row.rowNumber) && !_skipped.contains(x.row.rowNumber)).length ?? 0,
      'فشل البحث': _lookupErrors.length,
      'تعذر حفظ البيانات الحساسة': _outcomes.values.where((v) => v == 'partial').length,
      'أخطاء تقنية': _outcomes.values.where((v) => v == 'technical').length,
    };
    final accounted = counts.values.fold<int>(0, (a, b) => a + b);
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ملخص الاستيراد: ' + accounted.toString() + ' من ' + rows.length.toString() + ' صف',
          style: const TextStyle(fontWeight: FontWeight.w800)),
        ...counts.entries.map((entry) => ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(entry.key + ' (' + entry.value.toString() + ')'),
          children: rows.where((r) {
            final o = _outcomes[r.rowNumber];
            return switch (entry.key) {
              'تم إنشاء طالب جديد' => o == 'created',
              'تم ربط طالب موجود' => o == 'linked',
              'تم إرسالها للمراجعة' => o == 'review',
              'بانتظار الاعتماد' => o == 'pending',
              'تعذر حفظ البيانات الحساسة' => o == 'partial',
              'أخطاء تقنية' => o == 'technical',
              'أخطاء التحقق' => !r.isValid,
              'تم التخطي بقرار المستخدم' => _skipped.contains(r.rowNumber),
              'في انتظار القرار' => _matchClassification?.needsDecision.any((x) => x.row.rowNumber == r.rowNumber) == true && !_decisions.containsKey(r.rowNumber) && !_skipped.contains(r.rowNumber),
              'فشل البحث' => _lookupErrors.containsKey(r.rowNumber),
              'موجود بالفعل في الخدمة' => _matchClassification?.alreadyInService.any((x) => x.row.rowNumber == r.rowNumber) == true,
              _ => false,
            };
          }).map((r) => ListTile(
            dense: true, title: Text(r.rowNumber.toString() + '. ' + r.name),
            subtitle: Text(_messageForRow(r)),
            trailing: (_outcomes[r.rowNumber] == 'technical' || _outcomes[r.rowNumber] == 'partial')
                ? TextButton(onPressed: _importing ? null : () {
                    setState(() { _outcomes.remove(r.rowNumber); _finished = false; });
                    _executeImport();
                  }, child: const Text('إعادة المحاولة'))
                : null,
          )),
        )),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final profile = ref.watch(currentServantProfileProvider).value;
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final tourRole =
        profile?.role ?? (isSuperAdmin ? 'super_admin' : 'authenticated');

    final currentStageClasses = _selectedStageId != null
        ? (_stageClasses[_selectedStageId] ?? [])
        : <ServiceClass>[];

    return TourScreenHost(
      tour: StudentsTours.importStudentsExcelTour(
        hasParsedFile: _parseResult != null,
      ),
      role: tourRole,
      mode: TourLaunchMode.prompt,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'استيراد الطلاب من Excel',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        bottomNavigationBar: null,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: _loadingStructure
                ? const LoadingView(
                    message: 'جاري تحميل الفصول وإعدادات الاستيراد...',
                  )
                : ListView(
                    scrollCacheExtent: const ScrollCacheExtent.pixels(5000),
                    padding: EdgeInsets.fromLTRB(
                      MediaQuery.sizeOf(context).width < 650 ? 16 : 20,
                      20,
                      MediaQuery.sizeOf(context).width < 650 ? 16 : 20,
                      24,
                    ),
                    children: [
                      // Finished Success Banner
                      if (_finished) ...[
                        _buildResultSummary(),
                        const SizedBox(height: 24),
                      ],

                      // Step 1: Destination Selection
                      _buildSectionHeader(
                        'الخطوة 1: تحديد وجهة الاستيراد والفصل',
                        Icons.account_tree_outlined,
                      ),
                      SolidCard(
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_isClassLocked)
                              TourTarget(
                                id: 'import_excel_class_picker',
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.lock_outline_rounded,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'الوجهة محددة بفصلك المصرح لك إدارته: ${_lockedClassLabel ?? ''}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else ...[
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: _selectedStudyYear,
                                decoration: const InputDecoration(
                                  labelText: 'سنة الخدمة / السنة الدراسية *',
                                  prefixIcon: Icon(
                                    Icons.calendar_month_outlined,
                                  ),
                                ),
                                items: [
                                  for (final y in _studyYears)
                                    DropdownMenuItem(value: y, child: Text(y)),
                                ],
                                onChanged: (val) =>
                                    setState(() => _selectedStudyYear = val),
                              ),
                              const SizedBox(height: 16),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final isWide = constraints.maxWidth > 500;
                                  return Flex(
                                    direction: isWide
                                        ? Axis.horizontal
                                        : Axis.vertical,
                                    children: [
                                      Expanded(
                                        flex: isWide ? 1 : 0,
                                        child: DropdownButtonFormField<String>(
                                          isExpanded: true,
                                          initialValue: _selectedStageId,
                                          decoration: const InputDecoration(
                                            labelText: 'المرحلة الدراسية *',
                                            prefixIcon: Icon(
                                              Icons.layers_outlined,
                                            ),
                                          ),
                                          items: [
                                            for (final s in _stages)
                                              DropdownMenuItem(
                                                value: s.id,
                                                child: Text(s.name),
                                              ),
                                          ],
                                          onChanged: (newStageId) {
                                            if (newStageId == null) return;
                                            setState(() {
                                              _selectedStageId = newStageId;
                                              final classes =
                                                  _stageClasses[newStageId] ??
                                                  [];
                                              _selectedClassId =
                                                  classes.isNotEmpty
                                                  ? classes.first.id
                                                  : null;
                                            });
                                          },
                                        ),
                                      ),
                                      if (isWide)
                                        const SizedBox(width: 16)
                                      else
                                        const SizedBox(height: 14),
                                      Expanded(
                                        flex: isWide ? 1 : 0,
                                        child: TourTarget(
                                          id: 'import_excel_class_picker',
                                          child: DropdownButtonFormField<String>(
                                            isExpanded: true,
                                            initialValue: _selectedClassId,
                                            decoration: const InputDecoration(
                                              labelText:
                                                  'الفصل الدراسي المستهدف *',
                                              prefixIcon: Icon(
                                                Icons.class_outlined,
                                              ),
                                            ),
                                            items: [
                                              for (final c
                                                  in currentStageClasses)
                                                DropdownMenuItem(
                                                  value: c.id,
                                                  child: Text(c.name),
                                                ),
                                            ],
                                            onChanged: (newClassId) => setState(
                                              () =>
                                                  _selectedClassId = newClassId,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              'سيتم تسكين جميع الطلاب المستوردين في هذا الفصل بحالة «بانتظار الاعتماد».',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? AppDesignColors.darkMutedInk
                                    : AppDesignColors.lightMutedInk,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'طريقة التعامل مع طلاب الفصل الحاليين:',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const Text(
                              'وضع الاستبدال غير متاح حاليًا: المسار القديم يمرر معرّف الطالب العام بدل معرّف عضويته في الخدمة إلى عملية الحذف. تم إخفاء هذا الخيار لمنع مسار حذف غير موثوق، ولم يتم حذف أي بيانات.',
                              style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),

                      // Step 2: Download Template
                      _buildSectionHeader(
                        'الخطوة 2: تحميل قالب Excel الجاهز',
                        Icons.download_rounded,
                      ),
                      SolidCard(
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.only(bottom: 24),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF059669,
                                ).withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.table_view_rounded,
                                color: Color(0xFF059669),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'قالب استيراد الطلاب المعتمد (.xlsx)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'يحتوي القالب على العناوين الصحيحة، التنسيقات المطلوبة، وصف توضيحي استرشادي.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? AppDesignColors.darkMutedInk
                                          : AppDesignColors.lightMutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            TourTarget(
                              id: 'import_excel_download_template',
                              child: OutlinedButton.icon(
                                key: const Key(
                                  'download_excel_template_button',
                                ),
                                onPressed: () {
                                  ref
                                      .read(excelStudentImportServiceProvider)
                                      .downloadTemplate();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'تم تنزيل قالب Excel بنجاح.',
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.file_download_outlined,
                                  size: 20,
                                ),
                                label: const Text('تحميل القالب'),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Step 3: Pick & Parse File
                      _buildSectionHeader(
                        'الخطوة 3: اختيار ملف Excel وفحصه',
                        Icons.upload_file_rounded,
                      ),
                      SolidCard(
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          children: [
                            InkWell(
                              onTap: _parsingFile || _importing
                                  ? null
                                  : _pickAndParseFile,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.primary
                                        .withValues(alpha: 0.3),
                                    width: 1,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.03),
                                ),
                                child: Column(
                                  children: [
                                    TourTarget(
                                      id: 'import_excel_file_picker',
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 36,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (_parsingFile)
                                              const CircularProgressIndicator()
                                            else
                                              Icon(
                                                Icons.cloud_upload_outlined,
                                                size: 32,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                            const SizedBox(height: 6),
                                            Text(
                                              _pickedFile != null
                                                  ? _fileName
                                                  : 'اضغط لاختيار ملف Excel (.xlsx) من جهازك',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _pickedFile != null
                                          ? 'الحجم: ${(_fileSizeBytes / 1024).toStringAsFixed(1)} كيلوبايت - اضغط للتغيير'
                                          : 'يدعم الملفات بصيغة .xlsx فقط مع التحقق التلقائي من التكرار والبيانات',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? AppDesignColors.darkMutedInk
                                            : AppDesignColors.lightMutedInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Step 4: Preview & Validation Results
                      if (_parseResult != null) ...[
                        _buildSectionHeader(
                          'الخطوة 4: مراجعة البيانات قبل الاستيراد',
                          Icons.fact_check_outlined,
                        ),
                        _buildPreviewSummaryBar(),
                        const SizedBox(height: 16),
                        _buildParsedRowsList(),
                        if (_matchClassification != null) _buildDecisionList(),
                        const SizedBox(height: 24),

                        // Step 5: Execute Import Action
                        _buildSectionHeader(
                          'الخطوة 5: تأكيد الاستيراد',
                          Icons.send_rounded,
                        ),
                        SolidCard(
                          padding: const EdgeInsets.all(20),
                          margin: const EdgeInsets.only(bottom: 40),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'راجع المطابقات وحدد قرار كل صف. لن يتم إرسال التسجيلات قبل التأكيد النهائي، وستظل الصفوف غير المحسومة ظاهرة.',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  if (_parseResult!.hasErrors)
                                    OutlinedButton.icon(
                                      onPressed: _downloadErrorReport,
                                      icon: const Icon(
                                        Icons.download_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('تحميل تقرير الأخطاء'),
                                    ),
                                  const Spacer(),
                                  Expanded(child: _buildImportButton()),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildImportButton() {
    return SizedBox(width: double.infinity, child: FilledButton.icon(
      key: const Key('confirm_import_excel_button'),
      onPressed: _importing || _parseResult!.validRows.isEmpty ? null : _executeImport,
      icon: _importing ? const SizedBox(width: 18, height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : const Icon(Icons.check_circle_outline_rounded, size: 20),
      label: Text(_importing ? 'جاري التنفيذ...' :
        _matchClassification == null ? 'تحليل المطابقات' : 'تأكيد تنفيذ القرارات المحددة'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    ));
  }

  Widget _buildPreviewSummaryBar() {
    final res = _parseResult!;
    return Row(
      children: [
        Expanded(
          child: _summaryStatCard(
            'إجمالي الصفوف',
            res.totalRows.toString(),
            Theme.of(context).colorScheme.primary,
            Icons.format_list_numbered_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryStatCard(
            'صالحة للاستيراد',
            res.validRows.length.toString(),
            const Color(0xFF059669),
            Icons.check_circle_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryStatCard(
            'مكررة',
            res.duplicateRows.length.toString(),
            const Color(0xFFD97706),
            Icons.copy_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryStatCard(
            'بها أخطاء',
            res.errorRows.length.toString(),
            const Color(0xFFDC2626),
            Icons.error_outline_rounded,
          ),
        ),
      ],
    );
  }

  Widget _summaryStatCard(
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildParsedRowsList() {
    final rows = _parseResult!.rows;
    return SolidCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'معاينة سجلات الطلاب المستخرجة:',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final r = rows[index];
              final isDup = r.isDuplicate;
              final hasErr = r.errors.isNotEmpty;
              final semanticColors = AppColors.of(context);
              final Color badgeColor = hasErr
                  ? Theme.of(context).colorScheme.error
                  : isDup
                  ? semanticColors.warning.foreground
                  : semanticColors.present.foreground;
              final String badgeText = hasErr
                  ? 'خطأ'
                  : isDup
                  ? 'مكرر'
                  : 'جاهز';

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: badgeColor.withValues(alpha: 0.15),
                      child: Text(
                        '${r.rowNumber}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name.isEmpty ? '— اسم مفقود —' : r.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          if (r.school != null && r.school!.isNotEmpty)
                            Text(
                              r.school!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppDesignColors.lightMutedInk,
                              ),
                            ),
                          if (hasErr || isDup)
                            Text(
                              hasErr
                                  ? r.errors.join(' • ')
                                  : (r.duplicateReason ?? 'مكرر'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: badgeColor),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        r.phone ?? 'بدون هاتف',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppDesignColors.lightMutedInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(
                      status: hasErr
                          ? AppStatus.conflict
                          : isDup
                          ? AppStatus.pending
                          : AppStatus.present,
                      label: badgeText,
                    ),
                    if (hasErr || isDup) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: hasErr
                            ? r.errors.join('\n')
                            : (r.duplicateReason ?? 'مكرر'),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: badgeColor,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }


  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
