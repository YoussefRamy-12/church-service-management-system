import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/ui/app_ui.dart';
import '../../../core/features/service_feature.dart';
import '../../../core/features/service_features_provider.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../../../core/providers/service_branding_provider.dart';
import '../../../core/tour/tour.dart';
import '../../../core/ui/components/service_logo.dart';
import 'auth_providers.dart';
import 'tours/auth_admin_tours.dart';
import '../domain/entities/session_identity.dart';

class SystemAdminHomePage extends ConsumerStatefulWidget {
  const SystemAdminHomePage({super.key});
  @override
  ConsumerState<SystemAdminHomePage> createState() =>
      _SystemAdminHomePageState();
}

class _SystemAdminHomePageState extends ConsumerState<SystemAdminHomePage> {
  late Future<List<Map<String, dynamic>>> _services;
  late Future<int> _pendingServantCount;

  @override
  void initState() {
    super.initState();
    _services = _loadServices();
    _pendingServantCount = _loadPendingServantCount();
  }

  Future<List<Map<String, dynamic>>> _loadServices() async => await ref
      .read(supabaseClientProvider)
      .from('services')
      .select(
        'id, name, church_name, meeting_start_time, logo_path, logo_version',
      )
      .order('name');

  Future<int> _loadPendingServantCount() async {
    final rows = await ref
        .read(supabaseClientProvider)
        .from('servant_registration_requests')
        .select('auth_user_id')
        .eq('status', 'pending');
    return rows.length;
  }

  void _reloadServices() {
    final services = _loadServices();
    final pendingServants = _loadPendingServantCount();
    setState(() {
      _services = services;
      _pendingServantCount = pendingServants;
    });
  }

  Future<void> _signOut() async {
    await signOutAndGoToLogin(ref, context);
  }

  Map<String, bool> _allFeaturesEnabled() {
    final registry = ref.read(serviceFeatureRegistryProvider);
    return {for (final feature in registry.features) feature.key: true};
  }

  Future<Map<String, bool>> _loadServiceFeatures(String serviceId) async {
    final response = await ref.read(supabaseClientProvider).rpc(
      'get_service_features',
      params: {'p_service_id': serviceId},
    );
    final values = <String, bool>{};
    if (response is List) {
      for (final row in response.whereType<Map<String, dynamic>>()) {
        final key = row['feature_key'];
        final enabled = row['enabled'];
        if (key is String && enabled is bool) values[key] = enabled;
      }
    }
    if (values.isEmpty) {
      throw StateError('تعذر تحميل إعدادات وحدات الخدمة.');
    }
    final registry = ref.read(serviceFeatureRegistryProvider);
    return {
      for (final feature in registry.features)
        feature.key: values[feature.key] ?? (feature.key == 'bonus_points' ? false : true),
    };
  }

  Future<void> _createService() async {
    String? createdServiceId;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ServiceConfigurationDialog(
        initialFeatures: _allFeaturesEnabled(),
        onSave: (name, church, features) async {
          final client = ref.read(supabaseClientProvider);
          if (createdServiceId == null) {
            final id = const Uuid().v4();
            await client.from('services').insert({
              'id': id,
              'name': name,
              'church_name': church,
              'meeting_start_time': '15:00:00',
            });
            createdServiceId = id;
          } else {
            await client.from('services').update({
              'name': name,
              'church_name': church,
            }).eq('id', createdServiceId!);
          }
          await client.rpc('set_service_features', params: {
            'p_service_id': createdServiceId,
            'p_features': features,
          });
          await refreshServiceFeatures(ref, createdServiceId!);
        },
      ),
    );
    if (result != true || !mounted) return;
    _reloadServices();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إنشاء الخدمة وتفعيل إعدادات وحداتها. أضف الآن المرحلة والفصول من الإعدادات.'),
      ),
    );
  }

  Future<void> _editService(Map<String, dynamic> service) async {
    final serviceId = service['id'] as String;
    Map<String, bool> initialFeatures;
    try {
      initialFeatures = await _loadServiceFeatures(serviceId);
    } catch (error) {
      debugPrint('Service feature read failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحميل إعدادات وحدات الخدمة. حاول مرة أخرى.')),
        );
      }
      return;
    }
    if (!mounted) return;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ServiceConfigurationDialog(
        initialName: service['name']?.toString() ?? '',
        initialChurch: service['church_name']?.toString() ?? '',
        initialFeatures: initialFeatures,
        editing: true,
        onSave: (name, church, features) async {
          await ref.read(serviceDetailsUpdaterProvider)(
            serviceId: serviceId,
            name: name,
            churchName: church,
          );
          await ref.read(supabaseClientProvider).rpc(
            'set_service_features',
            params: {
              'p_service_id': serviceId,
              'p_features': features,
            },
          );
          await refreshServiceFeatures(ref, serviceId);
        },
      ),
    );
    if (result != true || !mounted) return;
    _reloadServices();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تعديل بيانات الخدمة ووحداتها.')),
    );
  }

  Future<void> _deleteService(Map<String, dynamic> service) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الخدمة؟'),
        content: Text(
          'سيتم حذف "${service['name']}". لا يمكن التراجع عن ذلك، وقد تمنع السجلات المرتبطة الحذف.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(supabaseClientProvider)
          .from('services')
          .delete()
          .eq('id', service['id']);
      if (!mounted) return;
      _reloadServices();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم حذف الخدمة.')));
    } catch (error) {
      debugPrint('Presentation operation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر حذف الخدمة. قد تحتوي على مراحل أو سجلات مرتبطة.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(currentSessionIdentityProvider);
    if (identity.isLoading) {
      return const Scaffold(
        body: LoadingView(message: 'جاري التحقق من صلاحية مسؤول النظام...'),
      );
    }
    if (identity.hasError) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.error_outline,
          title: 'تعذر التحقق من الحساب',
          message: 'تعذر التحقق من الحساب. حاول تسجيل الدخول مرة أخرى.',
          action: FilledButton(
            onPressed: () => context.go('/login'),
            child: const Text('العودة لتسجيل الدخول'),
          ),
        ),
      );
    }
    if (identity.value is! SuperAdminIdentity) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'هذه الصفحة لمسؤول النظام فقط',
          message: 'سجّل الدخول بحساب مسؤول النظام للوصول إلى الخدمات.',
          action: FilledButton(
            onPressed: () => context.go('/login'),
            child: const Text('تسجيل الدخول'),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: TourTarget(
          id: AuthAdminTourIds.adminHomeOverview,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: const Text('لوحة مسؤول النظام'),
          ),
        ),
        actions: [
          TourTarget(
            id: AuthAdminTourIds.adminRegistrationsButton,
            child: IconButton(
              key: const Key('admin_servant_registrations'),
              tooltip: 'طلبات تسجيل الخدام',
              onPressed: () => context.go('/admin/servant-registrations'),
              icon: const Icon(Icons.person_search_rounded),
            ),
          ),
          TourTarget(
            id: AuthAdminTourIds.adminAddServiceButton,
            child: IconButton(
              key: const Key('admin_add_service'),
              tooltip: 'إضافة خدمة',
              onPressed: _createService,
              icon: const Icon(Icons.add_business_rounded),
            ),
          ),
          IconButton(
            key: const Key('admin_logout'),
            tooltip: 'تسجيل الخروج',
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: AppContent(
        maxWidth: 1100,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _services,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingView(message: 'جاري تحميل الخدمات...');
            }
            if (snapshot.hasError) {
              return EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'تعذر تحميل الخدمات',
                message:
                    'تحقق من إعداد الاتصال أو صلاحية مسؤول النظام للوصول إلى الخدمات.',
                action: OutlinedButton.icon(
                  onPressed: _reloadServices,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              );
            }
            final services = snapshot.data ?? const [];
            return ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              children: [
                Text(
                  'لوحة مسؤول النظام',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'إدارة جميع الخدمات والخدام في المنظومة بكل سهولة.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _AdminSummary(
                      icon: Icons.church_rounded,
                      label: 'الخدمات المتاحة',
                      value: '${services.length}',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 14),
                    _AdminSummary(
                      icon: Icons.admin_panel_settings_rounded,
                      label: 'نوع الحساب',
                      value: 'مسؤول النظام',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Servant Registrations Hero Card
                FutureBuilder<int>(
                  future: _pendingServantCount,
                  builder: (context, countSnapshot) {
                    final count = countSnapshot.data;
                    final hasPending = count != null && count > 0;
                    return GlassCard(
                      key: const Key('admin_servant_registration_panel'),
                      borderRadius: 12,
                      padding: const EdgeInsets.all(18),
                      onTap: () => context.go('/admin/servant-registrations'),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color:
                                  (hasPending
                                          ? const Color(0xFFF59E0B)
                                          : Theme.of(
                                              context,
                                            ).colorScheme.primary)
                                      .withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    (hasPending
                                            ? const Color(0xFFF59E0B)
                                            : Theme.of(
                                                context,
                                              ).colorScheme.primary)
                                        .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Icon(
                              Icons.person_search_rounded,
                              color: hasPending
                                  ? const Color(0xFFB45309)
                                  : Theme.of(context).colorScheme.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'طلبات تسجيل الخدام',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    if (hasPending)
                                      GlassBadge(
                                        label: '$count بانتظار المراجعة',
                                        color: const Color(0xFFF59E0B),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  countSnapshot.hasError
                                      ? 'تعذر تحميل عدد الطلبات. افتح القائمة لمراجعتها.'
                                      : count == null
                                      ? 'جاري تحميل طلبات التسجيل...'
                                      : count == 0
                                      ? 'لا توجد طلبات معلقة حاليًا.'
                                      : 'توجد طلبات جديدة تحتاج إلى موافقة وربط بالخدمات.',
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                context.go('/admin/servant-registrations'),
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                            ),
                            label: const Text('مراجعة الطلبات'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Text(
                      'قائمة الخدمات المسجلة',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    GlassBadge(
                      label: '${services.length} خدمة',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    FilledButton.icon(
                      key: const Key('admin_add_service_btn'),
                      onPressed: _createService,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('خدمة جديدة'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (services.isEmpty)
                  const EmptyState(
                    icon: Icons.church_outlined,
                    title: 'لا توجد خدمات متاحة',
                    message:
                        'أضف خدمة إلى النظام أولًا لتتمكن من استكشاف بقية الشاشات.',
                  ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 768 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: services.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 168,
                      ),
                      itemBuilder: (context, index) {
                        final service = services[index];
                        return Card(
                          key: Key('admin_service_${service['id']}'),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    ServiceLogo(
                                      serviceId: service['id'] as String,
                                      serviceName:
                                          service['name']?.toString() ??
                                          'خدمة بدون اسم',
                                      logoPath: service['logo_path'] as String?,
                                      logoVersion:
                                          service['logo_version'] as int?,
                                      size: 44,
                                      fallback: Icon(
                                        Icons.church_rounded,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        service['name']?.toString() ??
                                            'خدمة بدون اسم',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                    IconButton(
                                      key: Key(
                                        'admin_service_edit_${service['id']}',
                                      ),
                                      tooltip: 'تعديل الخدمة',
                                      onPressed: () => _editService(service),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      key: Key(
                                        'admin_service_delete_${service['id']}',
                                      ),
                                      tooltip: 'حذف الخدمة',
                                      onPressed: () => _deleteService(service),
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  service['church_name']?.toString() ??
                                      'كنيسة غير محددة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (service['meeting_start_time'] != null)
                                  Text(
                                    'موعد الاجتماع: ${service['meeting_start_time']}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        key: Key(
                                          'admin_service_branding_${service['id']}',
                                        ),
                                        onPressed: () => context.go(
                                          '/service/${service['id']}/settings/branding',
                                        ),
                                        icon: const Icon(Icons.badge_outlined),
                                        label: const Text('بيانات الخدمة'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextButton.icon(
                                        onPressed: () => context.go(
                                          '/service/${service['id']}/dashboard',
                                        ),
                                        icon: const Icon(
                                          Icons.open_in_new,
                                          size: 16,
                                        ),
                                        label: const Text('فتح الخدمة'),
                                      ),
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
              ],
            );
          },
        ),
      ),
    );
  }
}

class ServiceConfigurationDialog extends ConsumerStatefulWidget {
  const ServiceConfigurationDialog({
    super.key,
    required this.initialFeatures,
    required this.onSave,
    this.initialName = '',
    this.initialChurch = '',
    this.editing = false,
  });

  final String initialName;
  final String initialChurch;
  final Map<String, bool> initialFeatures;
  final bool editing;
  final Future<void> Function(
    String name,
    String church,
    Map<String, bool> features,
  ) onSave;

  @override
  ConsumerState<ServiceConfigurationDialog> createState() =>
      ServiceConfigurationDialogState();
}

class ServiceConfigurationDialogState extends ConsumerState<ServiceConfigurationDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _church = TextEditingController(text: widget.initialChurch);
  late final Map<String, bool> _features = {...widget.initialFeatures};
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _church.dispose();
    super.dispose();
  }

  List<String> _dependencyWarnings(ServiceFeatureRegistry registry) {
    return registry.dependencyErrors(_features).map((key) {
      final descriptor = registry.descriptorFor(key);
      final label = descriptor?.labelAr ?? key;
      final groups = descriptor?.requiresAny ?? const <Set<String>>[];
      final requirementText = groups.map((group) {
        return group.map((dependency) {
          if (dependency == 'bonus_points') return 'نقاط إضافية';
          return registry.descriptorFor(dependency)?.labelAr ?? dependency;
        }).join(' أو ');
      }).join('، مع ضرورة استيفاء كل مجموعة');
      return '$label يتطلب تفعيل: $requirementText.';
    }).toList(growable: false);
  }

  Future<void> _save(ServiceFeatureRegistry registry) async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final warnings = _dependencyWarnings(registry);
    if (warnings.isNotEmpty) {
      setState(() => _error = warnings.join('\n'));
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        _name.text.trim(),
        _church.text.trim(),
        Map<String, bool>.unmodifiable(_features),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      debugPrint('Service feature save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'تعذر حفظ إعدادات وحدات الخدمة. تحقق من الاتصال وحاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(serviceFeatureRegistryProvider);
    final warnings = _dependencyWarnings(registry);
    final features = registry.features;

    return AlertDialog(
      title: Text(widget.editing ? 'تعديل الخدمة' : 'إضافة خدمة'),
      content: SizedBox(
        width: 520,
        height: 560,
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'اسم الخدمة *'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'أدخل اسم الخدمة'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _church,
                decoration: const InputDecoration(labelText: 'اسم الكنيسة *'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'أدخل اسم الكنيسة'
                    : null,
              ),
              const SizedBox(height: 20),
              Text(
                'الوحدات',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'حدد الوحدات المتاحة لجميع أعضاء هذه الخدمة. يمكن لمسؤول النظام فقط تعديل هذه الإعدادات.',
              ),
              const SizedBox(height: 8),
              for (final feature in features)
                SwitchListTile(
                  key: Key('service_feature_${feature.key}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(feature.labelAr),
                  value: _features[feature.key] ?? (feature.key == 'bonus_points' ? false : true),
                  onChanged: _saving
                      ? null
                      : (enabled) => setState(() {
                          _features[feature.key] = enabled;
                          _error = null;
                        }),
                ),
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  warnings.join('\n'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const Key('service_feature_save_error'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(registry),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.editing ? 'حفظ' : 'إنشاء'),
        ),
      ],
    );
  }
}

class _AdminSummary extends StatelessWidget {
  const _AdminSummary({
    required this.icon,
    required this.label,
    required this.value,
    this.color,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? Theme.of(context).colorScheme.primary;
    return Expanded(
      child: GlassCard(
        borderRadius: 12,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: resolvedColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: resolvedColor.withValues(alpha: 0.2)),
              ),
              child: Icon(icon, color: resolvedColor, size: 20),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: resolvedColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
