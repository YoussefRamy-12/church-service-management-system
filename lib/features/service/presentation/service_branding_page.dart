import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_colors.dart';
import 'widgets/service_palette_editor.dart';
import '../../../app/ui/app_ui.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/tour/tour.dart';
import '../domain/entities/service.dart';
import '../domain/exceptions/service_branding_exception.dart';
import '../domain/validators/logo_file_validator.dart';
import 'service_providers.dart';
import 'tours/service_settings_tours.dart';
import 'widgets/service_logo.dart';

class ServiceBrandingPage extends ConsumerStatefulWidget {
  const ServiceBrandingPage({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<ServiceBrandingPage> createState() =>
      _ServiceBrandingPageState();
}

class _ServiceBrandingPageState extends ConsumerState<ServiceBrandingPage> {
  final _formKey = GlobalKey<FormState>();
  final _arabicNameController = TextEditingController();
  final _englishNameController = TextEditingController();
  final _descriptionController = TextEditingController();

  late final ConnectivityService _connectivity;
  StreamSubscription<bool>? _connectivitySubscription;
  Service? _service;
  Uint8List? _pickedLogoBytes;
  String? _pickedLogoMimeType;
  String? _pickedLogoName;
  String? _errorMessage;
  bool _removeLogo = false;
  bool _loading = true;
  bool _connectivityLoaded = false;
  bool _isOnline = false;
  bool _saving = false;
  bool _allowPop = false;
  bool _showCleanupWarning = false;
  String? _palettePrimary;
  String? _paletteSecondary;
  String? _paletteAccent;
  PaletteSource _paletteSource = PaletteSource.auto;
  bool _paletteHexValid = true;
  bool _paletteContrastValid = true;
  bool _showPaletteLogoPrompt = false;

  @override
  void initState() {
    super.initState();
    _connectivity = ref.read(connectivityServiceProvider);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      (online) {
        if (mounted) {
          setState(() {
            _isOnline = online;
            _connectivityLoaded = true;
          });
        }
      },
    );
    Future.microtask(_initialise);
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _arabicNameController.dispose();
    _englishNameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _initialise() async {
    try {
      final online = await _connectivity.isOnline;
      if (mounted) {
        setState(() {
          _isOnline = online;
          _connectivityLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isOnline = false;
          _connectivityLoaded = true;
        });
      }
    }

    try {
      final service = await ref.read(
        serviceDetailsProvider(widget.serviceId).future,
      );
      if (!mounted) return;
      if (service != null) _setService(service);
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _friendlyError(error);
        _loading = false;
      });
    }
  }

  void _setService(Service service) {
    final previous = _service;
    final logoChanged = previous != null &&
        (previous.logoPath != service.logoPath ||
            previous.logoVersion != service.logoVersion);
    if (logoChanged && service.paletteSource == PaletteSource.auto) {
      _showPaletteLogoPrompt = true;
    }
    _service = service;
    _arabicNameController.text = service.name;
    _englishNameController.text = service.nameEn ?? '';
    _descriptionController.text = service.description ?? '';
    _palettePrimary = service.primaryColor;
    _paletteSecondary = service.secondaryColor;
    _paletteAccent = service.accentColor;
    _paletteSource = service.paletteSource;
    _pickedLogoBytes = null;
    _pickedLogoMimeType = null;
    _pickedLogoName = null;
    _removeLogo = false;
  }

  bool get _hasChanges {
    final service = _service;
    if (service == null) return false;
    return _arabicNameController.text.trim() != service.name ||
        _englishNameController.text.trim() != (service.nameEn ?? '') ||
        _descriptionController.text.trim() != (service.description ?? '') ||
        _palettePrimary != service.primaryColor ||
        _paletteSecondary != service.secondaryColor ||
        _paletteAccent != service.accentColor ||
        _paletteSource != service.paletteSource ||
        !_paletteHexValid ||
        _pickedLogoBytes != null ||
        _removeLogo;
  }

  String _friendlyError(Object error) {
    if (error is ServiceBrandingOfflineException) {
      return 'لا يمكن تعديل بيانات الخدمة أو رفع الشعار دون اتصال بالإنترنت.';
    }
    if (error is ServiceBrandingValidationException) {
      return error.message.contains('2 MB') ||
              error.message.contains('format') ||
              error.message.contains('image')
          ? 'اختر صورة PNG أو JPG أو WebP لا يتجاوز حجمها 2 ميجابايت.'
          : error.message;
    }
    return 'تعذر حفظ بيانات الخدمة. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.';
  }

  Future<void> _chooseLogo() async {
    setState(() => _errorMessage = null);
    try {
      final file = await ref.read(logoPickerProvider).pickLogo();
      if (file == null || !mounted) return;
      final bytes = file.bytes;
      final mimeType = LogoFileValidator.validate(
        fileName: file.name,
        bytes: bytes,
      );
      setState(() {
        _pickedLogoBytes = bytes;
        _pickedLogoMimeType = mimeType;
        _pickedLogoName = file.name;
        _removeLogo = false;
        _showPaletteLogoPrompt = _paletteSource == PaletteSource.auto;
      });
    } on ServiceBrandingValidationException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'تعذر اختيار الصورة. حاول مرة أخرى.';
        });
      }
    }
  }

  Future<void> _confirmRemoveLogo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إزالة شعار الخدمة؟'),
        content: const Text(
          'سيتم إزالة الشعار عند حفظ التغييرات. يمكنك التراجع قبل الحفظ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('إزالة الشعار'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() {
        _pickedLogoBytes = null;
        _pickedLogoMimeType = null;
        _pickedLogoName = null;
        _removeLogo = true;
        _showPaletteLogoPrompt = _paletteSource == PaletteSource.auto;
        _errorMessage = null;
      });
    }
  }

  Future<void> _save() async {
    if (!_isOnline) {
      setState(() {
        _errorMessage =
            'يمكنك عرض بيانات الخدمة دون اتصال، لكن يلزم الاتصال بالإنترنت لحفظ التعديلات.';
      });
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final service = _service;
    if (service == null) return;
    final paletteChanged =
        _palettePrimary != service.primaryColor ||
        _paletteSecondary != service.secondaryColor ||
        _paletteAccent != service.accentColor ||
        _paletteSource != service.paletteSource;
    if (!_paletteHexValid || (paletteChanged && !_paletteContrastValid)) {
      setState(() => _errorMessage = 'راجع صيغ HEX وتباين الألوان قبل الحفظ.');
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
      _showCleanupWarning = false;
    });

    try {
      final arabicName = _arabicNameController.text.trim();
      final englishName = _englishNameController.text.trim();
      final description = _descriptionController.text.trim();

      // Reuse the same service-details update path used by the system-admin
      // service editor. church_name is passed through unchanged.
      if (arabicName != service.name) {
        await ref.read(serviceDetailsUpdaterProvider)(
          serviceId: widget.serviceId,
          name: arabicName,
          churchName: service.churchName,
        );
      }

      if (englishName != (service.nameEn ?? '') ||
          description != (service.description ?? '') ||
          paletteChanged) {
        await ref.read(serviceRepositoryProvider).updateBranding(
          serviceId: widget.serviceId,
          nameEn: englishName.isEmpty ? null : englishName,
          description: description.isEmpty ? null : description,
          primaryColor: _palettePrimary,
          secondaryColor: _paletteSecondary,
          accentColor: _paletteAccent,
          paletteSource: _paletteSource,
          updatePalette: paletteChanged,
        );
      }

      if (_pickedLogoBytes != null && _pickedLogoMimeType != null) {
        await ref.read(serviceRepositoryProvider).uploadLogo(
          widget.serviceId,
          _pickedLogoBytes!,
          _pickedLogoMimeType!,
        );
        _showCleanupWarning =
            ref.read(serviceLogoCleanupFailedProvider);
      } else if (_removeLogo && service.logoPath != null) {
        await ref.read(serviceRepositoryProvider).removeLogo(widget.serviceId);
      }

      ref.invalidate(serviceDetailsProvider(widget.serviceId));
      final refreshed = await ref.read(
        serviceDetailsProvider(widget.serviceId).future,
      );
      // Refresh the scope only after the read-through cache has the saved row.
      ref.invalidate(serviceThemeBrandingProvider(widget.serviceId));
      if (service.logoPath != null) {
        ref.invalidate(
          serviceLogoBytesProvider((service.id, service.logoPath!, service.logoVersion)),
        );
      }
      if (refreshed != null && refreshed.logoPath != null) {
        ref.invalidate(
          serviceLogoBytesProvider((refreshed.id, refreshed.logoPath!, refreshed.logoVersion)),
        );
      }
      if (!mounted) return;
      if (refreshed != null) _setService(refreshed);
      setState(() {
        _saving = false;
        _errorMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ بيانات الخدمة بنجاح.')),
      );
    } catch (error) {
      if (!mounted) return;
      var displayError = error;
      try {
        if (!await _connectivity.isOnline) {
          displayError = const ServiceBrandingOfflineException();
        }
      } catch (_) {
        // Keep the original error when connectivity itself cannot be read.
      }
      setState(() {
        _saving = false;
        _errorMessage = _friendlyError(displayError);
      });
    }
  }

  Future<void> _handlePop(bool didPop, Object? result) async {
    if (didPop || !_hasChanges || _saving || _allowPop) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تجاهل التغييرات؟'),
        content: const Text('لديك تعديلات لم تُحفظ. هل تريد الخروج دون حفظها؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('البقاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('الخروج دون حفظ'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _allowPop = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(serviceBrandingAccessProvider(widget.serviceId));
    if (access.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (access.hasError || access.value != true) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'لا تملك صلاحية تعديل بيانات الخدمة',
          message: 'يقتصر هذا القسم على مسؤول النظام ومسؤولي الخدمة النشطين.',
        ),
      );
    }
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_service == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('بيانات الخدمة')),
        body: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'تعذر تحميل بيانات الخدمة',
          message: _errorMessage ?? 'تحقق من الاتصال ثم حاول مرة أخرى.',
          action: OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _loading = true;
                _errorMessage = null;
              });
              ref.invalidate(serviceDetailsProvider(widget.serviceId));
              _initialise();
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة المحاولة'),
          ),
        ),
      );
    }

    final service = _service!;
    final canEdit = _connectivityLoaded && _isOnline && !_saving;
    final warningColors = AppColors.of(context).warning;

    return PopScope<Object?>(
      canPop: (!_hasChanges && !_saving) || _allowPop,
      onPopInvokedWithResult: _handlePop,
      child: Scaffold(
        appBar: AppBar(title: const Text('بيانات الخدمة')),
        body: AppContent(
          maxWidth: 760,
          child: Form(
            key: _formKey,
            child: ListView(
              scrollCacheExtent: const ScrollCacheExtent.pixels(5000),
              padding: const EdgeInsets.symmetric(vertical: 20),
              children: [
                if (_connectivityLoaded && !_isOnline)
                  Container(
                    key: const Key('branding_offline_banner'),
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: warningColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: warningColors.foreground.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.cloud_off_rounded,
                            color: warningColors.foreground),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'أنت غير متصل بالإنترنت. يمكنك عرض بيانات الخدمة والشعار المحفوظ، لكن لا يمكن تعديلها أو حفظها دون اتصال.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: warningColors.foreground),
                          ),
                        ),
                      ],
                    ),
                  ),
                SolidCard(
                  padding: const EdgeInsets.all(18),
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الشعار',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: ServiceLogo(
                          serviceId: service.id,
                          serviceName: service.name,
                          logoPath: _removeLogo ? null : service.logoPath,
                          logoVersion: service.logoVersion,
                          previewBytes: _removeLogo ? null : _pickedLogoBytes,
                          size: 112,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_pickedLogoName != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            'الصورة المختارة: $_pickedLogoName',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          TourTarget(
                            id: ServiceSettingsTourIds.brandingForm,
                            child: OutlinedButton.icon(
                              key: const Key('branding_choose_logo'),
                              onPressed: canEdit ? _chooseLogo : null,
                              icon: const Icon(Icons.upload_file_rounded),
                              label: const Text('اختيار شعار'),
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('branding_remove_logo'),
                            onPressed: canEdit &&
                                    (service.logoPath != null ||
                                        _pickedLogoBytes != null)
                                ? _confirmRemoveLogo
                                : null,
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('إزالة الشعار'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'الصيغ المدعومة: PNG وJPG وWebP — الحد الأقصى 2 ميجابايت.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                ServicePaletteEditor(
                  extractPalette: ref.read(serviceLogoPaletteExtractorProvider),
                  logoBytes: _pickedLogoBytes ??
                      (service.logoPath == null
                          ? null
                          : ref.watch(serviceLogoBytesProvider((
                              service.id,
                              service.logoPath!,
                              service.logoVersion,
                            )).select((value) => value.asData?.value))),
                  logoRevision:
                      '${service.logoPath ?? 'none'}:${service.logoVersion ?? 0}:${_pickedLogoName ?? ''}',
                  initialPrimary: _palettePrimary,
                  initialSecondary: _paletteSecondary,
                  initialAccent: _paletteAccent,
                  initialSource: _paletteSource,
                  enabled: canEdit,
                  showLogoPrompt: _showPaletteLogoPrompt,
                  onDismissLogoPrompt: () {
                    setState(() => _showPaletteLogoPrompt = false);
                  },
                  onChanged: (palette) {
                    setState(() {
                      _palettePrimary = palette.primary;
                      _paletteSecondary = palette.secondary;
                      _paletteAccent = palette.accent;
                      _paletteSource = palette.source;
                      _paletteHexValid = palette.hexValid;
                      _paletteContrastValid = palette.contrastValid;
                    });
                  },
                ),
                const SizedBox(height: 16),
                SolidCard(
                  padding: const EdgeInsets.all(18),
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'معلومات الخدمة',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      TourTarget(
                        id: ServiceSettingsTourIds.brandingNameField,
                        child: TextFormField(
                          key: const Key('branding_arabic_name'),
                          controller: _arabicNameController,
                          enabled: canEdit,
                          onChanged: (_) => setState(() {}),
                          maxLength: 120,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'اسم الخدمة بالعربية *',
                            hintText: 'أدخل اسم الخدمة',
                          ),
                          validator: (value) {
                            final name = value?.trim() ?? '';
                            if (name.isEmpty) return 'اسم الخدمة مطلوب.';
                            if (name.runes.length > 120) {
                              return 'يجب ألا يزيد الاسم عن 120 حرفًا.';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('branding_english_name'),
                        controller: _englishNameController,
                        enabled: canEdit,
                        onChanged: (_) => setState(() {}),
                        maxLength: 120,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'اسم الخدمة بالإنجليزية',
                          hintText: 'Service name',
                        ),
                        validator: (value) =>
                            (value?.trim().runes.length ?? 0) > 120
                                ? 'يجب ألا يزيد الاسم الإنجليزي عن 120 حرفًا.'
                                : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('branding_description'),
                        controller: _descriptionController,
                        enabled: canEdit,
                        maxLength: 1000,
                        minLines: 4,
                        maxLines: 7,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'نبذة عن الخدمة',
                          alignLabelWithHint: true,
                          counterText:
                              '${_descriptionController.text.runes.length}/1000',
                        ),
                        validator: (value) =>
                            (value?.trim().runes.length ?? 0) > 1000
                                ? 'يجب ألا يزيد الوصف عن 1000 حرف.'
                                : null,
                      ),
                    ],
                  ),
                ),
                if (_showCleanupWarning)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 18, color: warningColors.foreground),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تم تحديث الشعار، لكن تعذر حذف النسخة السابقة من التخزين. يمكنك المتابعة؛ لم يتأثر الشعار الجديد.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: warningColors.foreground),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _errorMessage!,
                      key: const Key('branding_error_message'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                    ),
                  ),
                if (_saving) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    'جاري حفظ بيانات الخدمة...',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                ],
                TourTarget(
                  id: ServiceSettingsTourIds.brandingSaveButton,
                  child: FilledButton.icon(
                    key: const Key('branding_save'),
                    onPressed: canEdit ? _save : null,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('حفظ التغييرات'),
                  ),
                ),
                ],
              ),
            ),
          ),
        ),
      );
    }
  }
