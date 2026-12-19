import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/design/app_colors.dart';
import '../../../app/ui/app_ui.dart';
import '../../../core/config/config_provider.dart';
import '../../../core/network/network_error_formatter.dart';
import '../../../core/sync/sync_engine_provider.dart';
import '../../../core/tour/tour.dart';
import 'tours/students_tours.dart';
import '../../../core/sync/sync_operation.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../service/domain/entities/service_class.dart';
import '../../service/domain/entities/stage.dart';
import '../../service/domain/entities/service.dart';
import '../../service/presentation/service_providers.dart';
import '../data/online_student_repository.dart';
import '../domain/entities/sensitive_student_data.dart';
import '../domain/entities/student_candidate.dart';
import '../domain/entities/student_import_registration.dart';

typedef FindStudentCandidatesFn =
    Future<List<StudentCandidate>> Function({
      required String serviceId,
      required String name,
      DateTime? birthDate,
      String? phone,
    });

typedef RegisterServiceStudentV2Fn =
    Future<StudentRegistrationV2Result> Function({
      required String serviceId,
      required String name,
      DateTime? birthDate,
      String? phone,
      String? school,
      String? grade,
      bool isDeacon,
      String? notes,
      String? proposedClassId,
      required StudentRegistrationDecision decision,
      String? existingStudentId,
      required String idempotencyKey,
      required DateTime enrollmentDate,
    });

typedef UpsertStudentSensitiveDataFn =
    Future<void> Function(String studentId, Map<String, dynamic> data);

typedef FindStudentCandidatesV2Fn =
    Future<List<StudentCandidate>> Function({
      required String serviceId,
      required String name,
      DateTime? birthDate,
      String? phone,
    });

typedef RegisterServiceStudentV3Fn = Future<StudentImportRegistrationResult>
    Function({
      required String serviceId,
      required StudentRegistrationDecision decision,
      required String name,
      required DateTime birthDate,
      required String grade,
      required DateTime enrollmentDate,
      required String idempotencyKey,
      required String classId,
      String? existingStudentId,
      String? phone,
      String? photoPath,
      String? school,
      bool isDeacon,
      String status,
      String? proposedClassId,
      String? notes,
      String? importRunId,
    });

final findStudentCandidatesV2Provider = Provider<FindStudentCandidatesV2Fn>((ref) {
  return ({
    required String serviceId, required String name,
    DateTime? birthDate, String? phone,
  }) => OnlineStudentRepository(Supabase.instance.client).findStudentCandidatesV2(
    serviceId: serviceId, name: name, birthDate: birthDate, phone: phone,
  );
});

final registerServiceStudentV3Provider = Provider<RegisterServiceStudentV3Fn>((ref) {
  return ({
    required String serviceId, required StudentRegistrationDecision decision,
    required String name, required DateTime birthDate, required String grade,
    required DateTime enrollmentDate, required String idempotencyKey,
    required String classId, String? existingStudentId, String? phone,
    String? photoPath, String? school, bool isDeacon = false,
    String status = 'active', String? proposedClassId, String? notes,
    String? importRunId,
  }) => OnlineStudentRepository(Supabase.instance.client).registerServiceStudentV3(
    serviceId: serviceId, decision: decision, name: name, birthDate: birthDate,
    grade: grade, enrollmentDate: enrollmentDate, idempotencyKey: idempotencyKey,
    classId: classId, existingStudentId: existingStudentId, phone: phone,
    photoPath: photoPath, school: school, isDeacon: isDeacon, status: status,
    proposedClassId: proposedClassId, notes: notes, importRunId: importRunId,
  );
});

final upsertStudentSensitiveDataProvider =
    Provider<UpsertStudentSensitiveDataFn>((ref) {
      return (studentId, data) => OnlineStudentRepository(
        Supabase.instance.client,
      ).upsertSensitiveData(studentId, data);
    });

final findStudentCandidatesProvider = Provider<FindStudentCandidatesFn>((ref) {
  return ({
    required String serviceId,
    required String name,
    DateTime? birthDate,
    String? phone,
  }) => OnlineStudentRepository(Supabase.instance.client).findStudentCandidates(
    serviceId: serviceId,
    name: name,
    birthDate: birthDate,
    phone: phone,
  );
});

final registerServiceStudentV2Provider = Provider<RegisterServiceStudentV2Fn>((
  ref,
) {
  return ({
    required String serviceId,
    required String name,
    DateTime? birthDate,
    String? phone,
    String? school,
    String? grade,
    bool isDeacon = false,
    String? notes,
    String? proposedClassId,
    required StudentRegistrationDecision decision,
    String? existingStudentId,
    required String idempotencyKey,
    required DateTime enrollmentDate,
  }) => OnlineStudentRepository(Supabase.instance.client)
      .registerServiceStudentV2(
        serviceId: serviceId,
        name: name,
        birthDate: birthDate,
        phone: phone,
        school: school,
        grade: grade,
        isDeacon: isDeacon,
        notes: notes,
        proposedClassId: proposedClassId,
        decision: decision,
        existingStudentId: existingStudentId,
        idempotencyKey: idempotencyKey,
        enrollmentDate: enrollmentDate,
      );
});

class AddStudentPage extends ConsumerStatefulWidget {
  const AddStudentPage({
    super.key,
    required this.serviceId,
    this.initialStageId,
    this.initialClassId,
    this.className,
  });

  final String serviceId;
  final String? initialStageId;
  final String? initialClassId;
  final String? className;

  @override
  ConsumerState<AddStudentPage> createState() => _AddStudentPageState();
}

class _AddStudentPageState extends ConsumerState<AddStudentPage> {
  final _formKey = GlobalKey<FormState>();

  // Section 1: بيانات الطالب الأساسية
  final _name = TextEditingController();
  DateTime? _birthDate;
  final _studentPhone = TextEditingController();
  final _school = TextEditingController();
  bool _isDeacon = false;

  // Section 2: العنوان
  final _addressNumber = TextEditingController(); // رقم
  final _street = TextEditingController(); // شارع
  final _floor = TextEditingController(); // دور
  final _apartment = TextEditingController(); // شقة

  // Section 3: بيانات الأسرة
  final _fatherJob = TextEditingController(); // وظيفة الأب
  final _fatherPhone = TextEditingController(); // تليفون الأب
  final _motherName = TextEditingController(); // اسم الأم
  final _motherJob = TextEditingController(); // وظيفة الأم
  final _motherPhone = TextEditingController(); // تليفون الأم
  final _familySize = TextEditingController(); // عدد أفراد الأسرة
  final _birthOrder = TextEditingController(); // ترتيب الطالب بين إخوته

  // Section 4: بيانات الدراسة والخدمة
  String? _selectedStudyYear;
  String? _selectedStageId;
  String? _selectedClassId;
  final _confessor = TextEditingController(); // أب الاعتراف
  List<Stage> _stages = [];
  Map<String, List<ServiceClass>> _stageClasses = {};
  List<String> _studyYears = [];
  Service? _service;
  bool _loadingStructure = true;
  bool _isClassLocked = false;
  String? _lockedClassLabel;

  // Section 5: البيانات الصحية والحساسة
  final _medicalNotes = TextEditingController(); // ملاحظات صحية أو حساسية
  String? _financialStatus; // الحالة المادية للأسرة

  // Section 6: ملاحظات
  final _generalNotes = TextEditingController(); // ملاحظات عامة

  bool _saving = false;
  Timer? _candidateDebounce;
  StudentRegistrationDecision _decision = StudentRegistrationDecision.createNew;
  String? _existingStudentId;
  String _idempotencyKey = const Uuid().v4();
  DateTime _autoEnrollmentDate = DateTime.now();
  DateTime? _manualEnrollmentDate;
  DateTime get _effectiveEnrollmentDate =>
      _manualEnrollmentDate ?? _autoEnrollmentDate;
  bool _blockedByExistingService = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_scheduleCandidateCheck);
    _studentPhone.addListener(_scheduleCandidateCheck);
    _loadStructure();
  }

  @override
  void dispose() {
    _candidateDebounce?.cancel();
    _name.removeListener(_scheduleCandidateCheck);
    _studentPhone.removeListener(_scheduleCandidateCheck);
    _name.dispose();
    _studentPhone.dispose();
    _school.dispose();
    _addressNumber.dispose();
    _street.dispose();
    _floor.dispose();
    _apartment.dispose();
    _fatherJob.dispose();
    _fatherPhone.dispose();
    _motherName.dispose();
    _motherJob.dispose();
    _motherPhone.dispose();
    _familySize.dispose();
    _birthOrder.dispose();
    _confessor.dispose();
    _medicalNotes.dispose();
    _generalNotes.dispose();
    super.dispose();
  }

  Future<void> _loadStructure() async {
    setState(() => _loadingStructure = true);
    final serviceRepo = ref.read(serviceRepositoryProvider);
    Service? service;

    try {
      service = await serviceRepo.getService(widget.serviceId);
    } catch (_) {}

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

    final profile = await ref.read(currentServantProfileProvider.future);
    final isScoped =
        (profile?.role == 'class_servant' || profile?.role == 'class_leader') &&
        profile?.classId != null;

    String? preselectedStageId = widget.initialStageId;
    String? preselectedClassId =
        widget.initialClassId ?? (isScoped ? profile?.classId : null);
    String? lockedLabel = widget.className;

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
        _service = service;
        _selectedStudyYear = years.first;
        _selectedStageId = preselectedStageId;
        _selectedClassId = preselectedClassId;
        _isClassLocked = isScoped;
        _lockedClassLabel = lockedLabel;
        _loadingStructure = false;
      });
    }
  }

  void _scheduleCandidateCheck() {
    _candidateDebounce?.cancel();
    final isOffline = ref.read(offlineSyncEnabledProvider);
    if (isOffline) return;
    final name = _name.text.trim();
    final phone = _studentPhone.text.trim();
    if (name.isEmpty || (_birthDate == null && phone.isEmpty)) {
      return;
    }
    _candidateDebounce = Timer(const Duration(milliseconds: 600), () {
      _checkCandidates(showSheetIfFound: true);
    });
  }

  Future<void> _checkCandidates({required bool showSheetIfFound}) async {
    final name = _name.text.trim();
    final phone = _studentPhone.text.trim();
    if (name.isEmpty) return;
    try {
      final results = await ref.read(findStudentCandidatesProvider)(
        serviceId: widget.serviceId,
        name: name,
        birthDate: _birthDate,
        phone: phone.isEmpty ? null : phone,
      );
      if (!mounted) return;
      final alreadyInService = results.any((c) => c.alreadyInService);
      setState(() {
        _blockedByExistingService = alreadyInService;
      });
      if (showSheetIfFound && results.isNotEmpty) {
        await _showCandidateSheet(results);
      }
    } catch (_) {
      // Best-effort pre-check; server enforces on submit.
    }
  }

  Future<void> _showCandidateSheet(List<StudentCandidate> candidates) async {
    final content = Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'هل هذا هو نفس الطالب؟',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...candidates.map((c) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (c.age != null || c.serviceNames.isNotEmpty)
                        Text(
                          [
                            if (c.age != null) 'العمر: ${c.age}',
                            if (c.serviceNames.isNotEmpty)
                              'الخدمات: ${c.serviceNames.join('، ')}',
                          ].join(' • '),
                        ),
                      const SizedBox(height: 8),
                      if (c.alreadyInService)
                        const Text(
                          'هذا الطالب مسجل بالفعل في هذه الخدمة.',
                          style: TextStyle(color: AppDesignColors.lightError),
                        )
                      else
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _decision =
                                  StudentRegistrationDecision.linkExisting;
                              _existingStudentId = c.studentId;
                            });
                            Navigator.of(context).pop();
                          },
                          child: const Text('ربط الطالب الموجود بخدمتي'),
                        ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _decision = StudentRegistrationDecision.createNew;
                        _existingStudentId = null;
                      });
                      Navigator.of(context).pop();
                    },
                    child: const Text('هذا طالب مختلف'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _decision = StudentRegistrationDecision.sendForReview;
                        _existingStudentId = null;
                      });
                      Navigator.of(context).pop();
                    },
                    child: const Text('إرسال للمراجعة'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (kIsWeb) {
      await showDialog<void>(
        context: context,
        builder: (_) => Dialog(child: SingleChildScrollView(child: content)),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SingleChildScrollView(child: content),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تصحيح الحقول المطلوبة قبل المتابعة.'),
          backgroundColor: AppDesignColors.lightError,
        ),
      );
      return;
    }

    // Family size & birth order validation
    final famSize = int.tryParse(_familySize.text.trim());
    final bOrder = int.tryParse(_birthOrder.text.trim());
    final familyError = SensitiveStudentData.validateFamilyAndFinance(
      familySize: famSize,
      birthOrder: bOrder,
      financialStatus: _financialStatus,
    );

    if (familyError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(familyError),
          backgroundColor: AppDesignColors.lightError,
        ),
      );
      return;
    }

    if (_selectedClassId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تحديد الفصل الدراسي للتلميذ.'),
          backgroundColor: AppDesignColors.lightError,
        ),
      );
      return;
    }

    if (_birthDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تاريخ الميلاد مطلوب لتسجيل التلميذ.')),
      );
      return;
    }
    final matchingClasses = _stageClasses.values
        .expand((classes) => classes)
        .where((item) => item.id == _selectedClassId)
        .toList();
    if (matchingClasses.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تحديد الصف الدراسي.')));
      return;
    }
    final selectedClass = matchingClasses.first;

    if (_blockedByExistingService) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('هذا الطالب مسجل بالفعل في هذه الخدمة.'),
          backgroundColor: AppDesignColors.lightError,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final isOfflineSync = ref.read(offlineSyncEnabledProvider);
      final sensitiveData = <String, dynamic>{
        'father_job': _fatherJob.text.trim(),
        'father_phone': _fatherPhone.text.trim(),
        'mother_name': _motherName.text.trim(),
        'mother_job': _motherJob.text.trim(),
        'mother_phone': _motherPhone.text.trim(),
        'family_size': famSize,
        'birth_order': bOrder,
        'confessor': _confessor.text.trim(),
        'medical_notes': _medicalNotes.text.trim(),
        'financial_status': _financialStatus,
        'address_building': _addressNumber.text.trim(),
        'address_street': _street.text.trim(),
        'address_floor': _floor.text.trim(),
        'address_apartment': _apartment.text.trim(),
        'study_year': _selectedStudyYear,
      };

      if (!isOfflineSync) {
        final v2Result = await ref.read(registerServiceStudentV2Provider)(
          serviceId: widget.serviceId,
          name: _name.text.trim(),
          birthDate: _birthDate,
          phone: _studentPhone.text.trim().isEmpty
              ? null
              : _studentPhone.text.trim(),
          school: _school.text.trim().isEmpty ? null : _school.text.trim(),
          grade: selectedClass.name,
          isDeacon: _isDeacon,
          notes: _generalNotes.text.trim().isEmpty
              ? null
              : _generalNotes.text.trim(),
          proposedClassId: _selectedClassId!,
          decision: _decision,
          existingStudentId: _existingStudentId,
          idempotencyKey: _idempotencyKey,
          enrollmentDate: _effectiveEnrollmentDate,
        );
        if (v2Result.outcome == 'created_new' && v2Result.studentId != null) {
          if (sensitiveData.values.any(
            (v) => v != null && v.toString().trim().isNotEmpty,
          )) {
            try {
              await ref.read(upsertStudentSensitiveDataProvider)(
                v2Result.studentId!,
                sensitiveData,
              );
            } catch (_) {
              if (!mounted) return;
              // Keep _idempotencyKey so a retry replays and saves sensitive data.
              setState(() => _saving = false);

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'تم إنشاء الطالب ولكن تعذر حفظ البيانات الحساسة. يمكنك إعادة المحاولة.',
                  ),
                  backgroundColor: AppDesignColors.lightError,
                ),
              );
              return;
            }
          }
        }
        if (!mounted) return;
        _idempotencyKey = const Uuid().v4();
        _autoEnrollmentDate = DateTime.now();
        _manualEnrollmentDate = null;
        final String message;
        final Color bgColor;
        if (v2Result.outcome == 'queued_for_review') {
          message =
              'تم إرسال الطلب للمراجعة. لم تُحفظ البيانات الحساسة ويمكن إضافتها لاحقًا من صفحة الطالب.';
          bgColor = AppColors.of(context).present.foreground;
        } else if (v2Result.outcome == 'linked_existing') {
          message =
              'تم ربط الطالب بخدمتك. لم تُحفظ البيانات الحساسة ويمكن إضافتها لاحقًا من صفحة الطالب.';
          bgColor = AppColors.of(context).present.foreground;
        } else if (v2Result.outcome == 'created_new') {
          message = 'تم تسجيل التلميذ بنجاح وبانتظار الاعتماد.';
          bgColor = AppColors.of(context).present.foreground;
        } else {
          message = 'تعذر تحديد نتيجة تسجيل الطالب. يرجى التحقق من القائمة.';
          bgColor = AppDesignColors.lightError;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: bgColor),
        );
        Navigator.of(context).pop();
        return;
      }

      final v2Payload = <String, dynamic>{
        'p_service_id': widget.serviceId,
        'p_name': _name.text.trim(),
        'p_birth_date': _birthDate?.toIso8601String().split('T').first,
        'p_phone': _studentPhone.text.trim().isEmpty
            ? null
            : _studentPhone.text.trim(),
        'p_photo_path': null,
        'p_school': _school.text.trim().isEmpty ? null : _school.text.trim(),
        'p_grade': selectedClass.name,
        'p_is_deacon': _isDeacon,
        'p_enrollment_date': _effectiveEnrollmentDate.toUtc().toIso8601String(),
        'p_notes': _generalNotes.text.trim().isEmpty
            ? null
            : _generalNotes.text.trim(),
        'p_class_id': null,
        'p_proposed_class_id': _selectedClassId!,
        'p_status': 'pending',
        'p_decision': StudentRegistrationDecision.sendForReview.wireValue,
        'p_existing_student_id': null,
        'p_idempotency_key': _idempotencyKey,
      };

      await ref
          .read(syncQueueRepositoryProvider)
          .enqueue(
            SyncOperation(
              operationId: _idempotencyKey,
              entityType: 'student',
              operationType: 'register_service_student_v2',
              payloadJson: jsonEncode(v2Payload),
            ),
          );

      if (!mounted) return;
      _idempotencyKey = const Uuid().v4();
      _autoEnrollmentDate = DateTime.now();
      _manualEnrollmentDate = null;

      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'تم حفظ الطلب محليًا للمراجعة؛ سيتم فحص التكرار تلقائيًا عند المزامنة.',
          ),
          backgroundColor: AppColors.of(context).present.foreground,
        ),
      );

      Navigator.of(context).pop();
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (mounted) {
        setState(() => _saving = false);
        final raw = error.toString();
        if (raw.contains('possible_duplicate')) {
          await _checkCandidates(showSheetIfFound: true);
          return;
        }
        if (raw.contains('candidate_no_longer_matches')) {
          await _checkCandidates(showSheetIfFound: false);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تغيرت بيانات المرشح، تم تحديث قائمة المرشحين.'),
              backgroundColor: AppDesignColors.lightError,
            ),
          );
          return;
        }
        const messages = <String, String>{
          'required_student_fields_missing':
              'بيانات ناقصة: الاسم وتاريخ الميلاد والصف وتاريخ الالتحاق مطلوبة.',
          'student_already_in_service': 'هذا الطالب مسجل بالفعل في هذه الخدمة.',
          'membership_write_not_authorized':
              'ليس لديك صلاحية تسجيل طالب في هذا الفصل.',
          'service_access_required': 'ليس لديك صلاحية على هذه الخدمة.',
          'idempotency_key_reused_with_different_payload':
              'تغيرت البيانات بعد المحاولة السابقة. أعد فتح الصفحة وحاول مرة أخرى.',
        };
        for (final entry in messages.entries) {
          if (raw.contains(entry.key)) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(entry.value),
                backgroundColor: AppDesignColors.lightError,
              ),
            );
            return;
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذر تسجيل التلميذ: ${NetworkErrorFormatter.format(error)}',
            ),
            backgroundColor: AppDesignColors.lightError,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final profileState = ref.watch(currentServantProfileProvider);
    final profile = profileState.hasValue ? profileState.value : null;
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final tourRole =
        profile?.role ?? (isSuperAdmin ? 'super_admin' : 'authenticated');

    final currentStageClasses = _selectedStageId != null
        ? (_stageClasses[_selectedStageId] ?? [])
        : <ServiceClass>[];

    return TourScreenHost(
      tour: StudentsTours.addStudentTour(),
      role: tourRole,
      mode: TourLaunchMode.prompt,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'إضافة طالب جديد',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: _loadingStructure
                ? const LoadingView(message: 'جاري تحميل الهيكل والفصول...')
                : Form(
                    key: _formKey,
                    child: ListView(
                      scrollCacheExtent: const ScrollCacheExtent.pixels(5000),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      children: [
                        if (ref.watch(offlineSyncEnabledProvider))
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.4),
                              ),
                            ),
                            child: const Text(
                              'ملاحظة: يجب إدخال البيانات الحساسة بعد مراجعة التكرار عند المزامنة.',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        // Header Intro Card
                        AppSurface(
                          padding: const EdgeInsets.all(18),
                          borderRadius: 12,
                          margin: const EdgeInsets.only(bottom: 24),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.person_add_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'استمارة تسجيل تلميذ متكاملة',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _service == null
                                          ? 'إضافة طالب إلى الخدمة المحددة'
                                          : '${_service!.name} — ${_service!.churchName}',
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
                            ],
                          ),
                        ),

                        // ==========================================
                        // Section 1: بيانات الطالب الأساسية
                        // ==========================================
                        _buildSectionHeader(
                          '1. بيانات الطالب الأساسية',
                          Icons.person_outline_rounded,
                        ),
                        SolidCard(
                          padding: const EdgeInsets.all(20),
                          margin: const EdgeInsets.only(bottom: 24),
                          child: Column(
                            children: [
                              TourTarget(
                                id: 'add_student_name',
                                child: TextFormField(
                                  key: const Key('add_student_name'),
                                  controller: _name,
                                  keyboardType: TextInputType.name,
                                  decoration: const InputDecoration(
                                    labelText: 'الاسم الكامل للطالب *',
                                    hintText: 'مثال: كيرلس أمير عزيز خليل',
                                    prefixIcon: Icon(Icons.badge_outlined),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'الاسم بالكامل إلزامي';
                                    }
                                    final words = value.trim().split(
                                      RegExp(r'\s+'),
                                    );
                                    if (words.length < 2) {
                                      return 'يجب إدخال اسم ثنائي أو ثلاثي على الأقل';
                                    }
                                    return null;
                                  },
                                  textInputAction: TextInputAction.next,
                                ),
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
                                        child: _datePickerTile(
                                          title: 'تاريخ الميلاد',
                                          value: _birthDate,
                                          icon: Icons.cake_outlined,
                                          onPick: () async {
                                            final now = DateTime.now();
                                            final picked = await showDatePicker(
                                              context: context,
                                              initialDate:
                                                  _birthDate ??
                                                  DateTime(now.year - 11),
                                              firstDate: DateTime(
                                                now.year - 30,
                                              ),
                                              lastDate: now,
                                              helpText:
                                                  'اختر تاريخ ميلاد الطالب',
                                            );
                                            if (picked != null) {
                                              setState(
                                                () => _birthDate = picked,
                                              );
                                            }
                                          },
                                          onClear: () =>
                                              setState(() => _birthDate = null),
                                        ),
                                      ),
                                      if (isWide)
                                        const SizedBox(width: 16)
                                      else
                                        const SizedBox(height: 12),
                                      Expanded(
                                        flex: isWide ? 1 : 0,
                                        child: TextFormField(
                                          controller: _studentPhone,
                                          decoration: const InputDecoration(
                                            labelText: 'تليفون الطالب',
                                            hintText: '01xxxxxxxxx',
                                            prefixIcon: Icon(
                                              Icons.phone_iphone_outlined,
                                            ),
                                          ),
                                          keyboardType: TextInputType.phone,
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),
                                    ],
                                  );
                                },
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
                                        child: TextFormField(
                                          controller: _school,
                                          keyboardType: TextInputType.text,
                                          decoration: const InputDecoration(
                                            labelText: 'المدرسة',
                                            prefixIcon: Icon(
                                              Icons.school_outlined,
                                            ),
                                          ),
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),
                                      if (isWide)
                                        const SizedBox(width: 16)
                                      else
                                        const SizedBox(height: 12),
                                      Expanded(
                                        flex: isWide ? 1 : 0,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? AppDesignColors
                                                      .darkSurfaceSubtle
                                                : AppDesignColors
                                                      .lightSurfaceSubtle,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: isDark
                                                  ? AppDesignColors.darkBorder
                                                  : AppDesignColors
                                                        .lightBorderSubtle,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.church_outlined,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                              const SizedBox(width: 10),
                                              const Expanded(
                                                child: Text(
                                                  'شماس',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                _isDeacon ? 'نعم' : 'لا',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: _isDeacon
                                                      ? theme
                                                            .colorScheme
                                                            .primary
                                                      : theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Switch(
                                                key: const Key(
                                                  'add_student_is_deacon',
                                                ),
                                                value: _isDeacon,
                                                onChanged: (val) => setState(
                                                  () => _isDeacon = val,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        if (!ref.watch(offlineSyncEnabledProvider)) ...[
                          // ==========================================
                          // Section 2: العنوان
                          // ==========================================
                          _buildSectionHeader(
                            '2. العنوان',
                            Icons.location_on_outlined,
                          ),
                          SolidCard(
                            padding: const EdgeInsets.all(20),
                            margin: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              children: [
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
                                          child: TextFormField(
                                            controller: _addressNumber,
                                            decoration: const InputDecoration(
                                              labelText: 'رقم (العقار)',
                                              hintText: 'مثال: 14',
                                              prefixIcon: Icon(
                                                Icons.numbers_outlined,
                                              ),
                                            ),
                                            keyboardType: TextInputType.text,
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                        if (isWide)
                                          const SizedBox(width: 16)
                                        else
                                          const SizedBox(height: 14),
                                        Expanded(
                                          flex: isWide ? 2 : 0,
                                          child: TextFormField(
                                            controller: _street,
                                            decoration: const InputDecoration(
                                              labelText: 'شارع',
                                              hintText: 'مثال: شارع عياد بك',
                                              prefixIcon: Icon(
                                                Icons.add_road_outlined,
                                              ),
                                            ),
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 14),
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
                                          child: TextFormField(
                                            controller: _floor,
                                            decoration: const InputDecoration(
                                              labelText: 'دور',
                                              hintText: 'مثال: 3',
                                              prefixIcon: Icon(
                                                Icons.stairs_outlined,
                                              ),
                                            ),
                                            keyboardType: TextInputType.text,
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                        if (isWide)
                                          const SizedBox(width: 16)
                                        else
                                          const SizedBox(height: 14),
                                        Expanded(
                                          flex: isWide ? 1 : 0,
                                          child: TextFormField(
                                            controller: _apartment,
                                            decoration: const InputDecoration(
                                              labelText: 'شقة',
                                              hintText: 'مثال: 6',
                                              prefixIcon: Icon(
                                                Icons.door_front_door_outlined,
                                              ),
                                            ),
                                            keyboardType: TextInputType.text,
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),

                          // ==========================================
                          // Section 3: بيانات الأسرة
                          // ==========================================
                          _buildSectionHeader(
                            '3. بيانات الأسرة',
                            Icons.family_restroom_outlined,
                          ),
                          SolidCard(
                            padding: const EdgeInsets.all(20),
                            margin: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              children: [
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
                                          child: TextFormField(
                                            controller: _fatherJob,
                                            decoration: const InputDecoration(
                                              labelText: 'وظيفة الأب',
                                              hintText: 'مثال: محاسب',
                                              prefixIcon: Icon(
                                                Icons.work_outline_rounded,
                                              ),
                                            ),
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                        if (isWide)
                                          const SizedBox(width: 16)
                                        else
                                          const SizedBox(height: 14),
                                        Expanded(
                                          flex: isWide ? 1 : 0,
                                          child: TextFormField(
                                            controller: _fatherPhone,
                                            decoration: const InputDecoration(
                                              labelText: 'تليفون الأب',
                                              hintText: '01xxxxxxxxx',
                                              prefixIcon: Icon(
                                                Icons.phone_outlined,
                                              ),
                                            ),
                                            keyboardType: TextInputType.phone,
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 14),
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
                                          child: TextFormField(
                                            controller: _motherName,
                                            keyboardType: TextInputType.name,
                                            decoration: const InputDecoration(
                                              labelText: 'اسم الأم',
                                              hintText: 'مثال: مريم نبيل',
                                              prefixIcon: Icon(
                                                Icons.face_3_outlined,
                                              ),
                                            ),
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                        if (isWide)
                                          const SizedBox(width: 16)
                                        else
                                          const SizedBox(height: 14),
                                        Expanded(
                                          flex: isWide ? 1 : 0,
                                          child: TextFormField(
                                            controller: _motherJob,
                                            decoration: const InputDecoration(
                                              labelText: 'وظيفة الأم',
                                              hintText:
                                                  'مثال: ربة منزل / معلمة',
                                              prefixIcon: Icon(
                                                Icons.work_history_outlined,
                                              ),
                                            ),
                                            textInputAction:
                                                TextInputAction.next,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _motherPhone,
                                  decoration: const InputDecoration(
                                    labelText: 'تليفون الأم',
                                    hintText: '01xxxxxxxxx',
                                    prefixIcon: Icon(
                                      Icons.contact_phone_outlined,
                                    ),
                                  ),
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 14),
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
                                          child: TextFormField(
                                            controller: _familySize,
                                            decoration: const InputDecoration(
                                              labelText: 'عدد أفراد الأسرة',
                                              hintText: 'مثال: 5',
                                              prefixIcon: Icon(
                                                Icons.groups_outlined,
                                              ),
                                            ),
                                            keyboardType: TextInputType.number,
                                            textInputAction:
                                                TextInputAction.next,
                                            validator: (val) {
                                              if (val != null &&
                                                  val.trim().isNotEmpty) {
                                                final n = int.tryParse(
                                                  val.trim(),
                                                );
                                                if (n == null || n <= 0) {
                                                  return 'يجب أن يكون رقمًا موجبًا';
                                                }
                                              }
                                              return null;
                                            },
                                          ),
                                        ),
                                        if (isWide)
                                          const SizedBox(width: 16)
                                        else
                                          const SizedBox(height: 14),
                                        Expanded(
                                          flex: isWide ? 1 : 0,
                                          child: TextFormField(
                                            controller: _birthOrder,
                                            decoration: const InputDecoration(
                                              labelText:
                                                  'ترتيب الطالب بين إخوته',
                                              hintText: 'مثال: 2',
                                              prefixIcon: Icon(
                                                Icons
                                                    .format_list_numbered_rounded,
                                              ),
                                            ),
                                            keyboardType: TextInputType.number,
                                            textInputAction:
                                                TextInputAction.next,
                                            validator: (val) {
                                              if (val != null &&
                                                  val.trim().isNotEmpty) {
                                                final n = int.tryParse(
                                                  val.trim(),
                                                );
                                                if (n == null || n <= 0) {
                                                  return 'يجب أن يكون رقمًا موجبًا';
                                                }
                                                final fam = int.tryParse(
                                                  _familySize.text.trim(),
                                                );
                                                if (fam != null && n > fam) {
                                                  return 'لا يتجاوز عدد أفراد الأسرة ($fam)';
                                                }
                                              }
                                              return null;
                                            },
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],

                        // ==========================================
                        // Section 4: بيانات الدراسة والخدمة
                        // ==========================================
                        _buildSectionHeader(
                          '4. بيانات الدراسة والخدمة',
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
                                  id: 'add_student_class_picker',
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    margin: const EdgeInsets.only(bottom: 16),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.lock_outline_rounded,
                                          color: theme.colorScheme.primary,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'التسكين محدد بفصلك المسند: ${_lockedClassLabel ?? ''}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else ...[
                                DropdownButtonFormField<String>(
                                  key: const Key('add_student_year_dropdown'),
                                  isExpanded: true,
                                  initialValue: _selectedStudyYear,
                                  decoration: const InputDecoration(
                                    labelText: 'السنة الدراسية *',
                                    prefixIcon: Icon(
                                      Icons.calendar_month_outlined,
                                    ),
                                  ),
                                  items: [
                                    for (final y in _studyYears)
                                      DropdownMenuItem(
                                        value: y,
                                        child: Text(y),
                                      ),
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
                                            key: const Key(
                                              'add_student_stage_dropdown',
                                            ),
                                            isExpanded: true,
                                            initialValue: _selectedStageId,
                                            decoration: const InputDecoration(
                                              labelText: 'المرحلة *',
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
                                            id: 'add_student_class_picker',
                                            child:
                                                DropdownButtonFormField<String>(
                                                  key: const Key(
                                                    'add_student_class_dropdown',
                                                  ),
                                                  isExpanded: true,
                                                  initialValue:
                                                      _selectedClassId,
                                                  decoration:
                                                      const InputDecoration(
                                                        labelText: 'الفصل *',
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
                                                  validator: (val) =>
                                                      val == null
                                                      ? 'اختر الفصل'
                                                      : null,
                                                  onChanged: (newClassId) =>
                                                      setState(
                                                        () => _selectedClassId =
                                                            newClassId,
                                                      ),
                                                ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _confessor,
                                keyboardType: TextInputType.text,
                                decoration: const InputDecoration(
                                  labelText: 'أب الاعتراف',
                                  hintText: 'مثال: أبونا بيشوي',
                                  prefixIcon: Icon(Icons.church_outlined),
                                ),
                                textInputAction: TextInputAction.next,
                              ),
                            ],
                          ),
                        ),

                        if (!ref.watch(offlineSyncEnabledProvider)) ...[
                          // ==========================================
                          // Section 5: البيانات الصحية والحساسة
                          // ==========================================
                          _buildSectionHeader(
                            '5. البيانات الصحية والحساسة',
                            Icons.health_and_safety_outlined,
                          ),
                          SolidCard(
                            padding: const EdgeInsets.all(20),
                            margin: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TextFormField(
                                  controller: _medicalNotes,
                                  keyboardType: TextInputType.multiline,
                                  decoration: const InputDecoration(
                                    labelText: 'ملاحظات صحية أو حساسية',
                                    hintText:
                                        'حساسية طعام، أدوية مستمرة، أمراض مزمنة...',
                                    prefixIcon: Icon(
                                      Icons.medical_services_outlined,
                                    ),
                                  ),
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 16),
                                DropdownButtonFormField<String>(
                                  key: const Key(
                                    'add_student_financial_status',
                                  ),
                                  initialValue: _financialStatus,
                                  decoration: const InputDecoration(
                                    labelText: 'الحالة المادية للأسرة',
                                    prefixIcon: Icon(
                                      Icons.account_balance_wallet_outlined,
                                    ),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: null,
                                      child: Text('غير محدد'),
                                    ),
                                    DropdownMenuItem(
                                      value: FinancialStatus.natural,
                                      child: Text(FinancialStatus.natural),
                                    ),
                                    DropdownMenuItem(
                                      value: FinancialStatus.brothersOfLord,
                                      child: Text(
                                        FinancialStatus.brothersOfLord,
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: FinancialStatus.hiddenFamily,
                                      child: Text(FinancialStatus.hiddenFamily),
                                    ),
                                  ],
                                  onChanged: (val) =>
                                      setState(() => _financialStatus = val),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // ==========================================
                        // Section 6: ملاحظات
                        // ==========================================
                        _buildSectionHeader('6. ملاحظات', Icons.notes_rounded),
                        SolidCard(
                          padding: const EdgeInsets.all(20),
                          margin: const EdgeInsets.only(bottom: 24),
                          child: TextFormField(
                            controller: _generalNotes,
                            keyboardType: TextInputType.multiline,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظات عامة',
                              hintText: 'أي ملاحظات إضافية عن التلميذ...',
                              prefixIcon: Icon(Icons.comment_outlined),
                            ),
                            minLines: 2,
                            maxLines: 4,
                          ),
                        ),

                        const SizedBox(height: 16),
                        _datePickerTile(
                          title: 'تاريخ الالتحاق (اختياري، الافتراضي اليوم)',
                          value: _manualEnrollmentDate,
                          icon: Icons.event_available_outlined,
                          onPick: () async {
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _manualEnrollmentDate ?? now,
                              firstDate: DateTime(now.year - 10),
                              lastDate: now,
                              helpText: 'اختر تاريخ الالتحاق',
                            );
                            if (picked != null) {
                              setState(() => _manualEnrollmentDate = picked);
                            }
                          },
                          onClear: () =>
                              setState(() => _manualEnrollmentDate = null),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      child: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 2,
                    child: TourTarget(
                      id: 'add_student_submit',
                      child: FilledButton.icon(
                        key: const Key('add_student_submit'),
                        onPressed: _saving ? null : _submit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: theme.colorScheme.primary,
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          _saving
                              ? 'جاري الحفظ والترميز...'
                              : 'تسجيل التلميذ في الخدمة',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12, start: 4),
      child: Row(
        children: [
          Icon(icon, color: primary, size: 20),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _datePickerTile({
    required String title,
    required DateTime? value,
    required IconData icon,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    final hasVal = value != null;
    final text = hasVal
        ? DateFormat('yyyy-MM-dd').format(value)
        : 'انقر لتحديد التاريخ';

    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: title,
          prefixIcon: Icon(icon),
          suffixIcon: hasVal
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  tooltip: 'مسح',
                  onPressed: onClear,
                )
              : const Icon(Icons.calendar_month_outlined, size: 20),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: hasVal ? null : Colors.grey.shade500,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
