import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'help_content.dart';
import 'tours/help_tour.dart';
import 'content/help_feature_registry.dart';

class HelpPage extends ConsumerStatefulWidget {
  const HelpPage({super.key, this.initialFaqId, this.initialCategory, this.serviceId});

  final String? initialFaqId;
  final String? initialCategory;
  final String? serviceId;

  @override
  ConsumerState<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends ConsumerState<HelpPage> {
  late final TextEditingController _searchController;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.initialCategory ?? '',
    );
    _query = widget.initialCategory ?? '';
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(helpFaqsProvider);
    final servantProfile = ref.watch(currentServantProfileProvider);
    final role = servantProfile.hasValue ? servantProfile.value?.role : null;
    final featureRegistry = ref.watch(serviceFeatureRegistryProvider);
    final featureState = widget.serviceId == null
        ? null
        : ref.watch(serviceFeaturesProvider(widget.serviceId!));
    final featureFlags = featureState == null
        ? null
        : featureState.hasValue
            ? featureState.value!
            : ServiceFeatureSnapshot.offlineDefaults(featureRegistry);
    final visibleFeatureIds = visibleHelpFeatureIdsForRole(
      role,
      featureRegistry,
      featureFlags,
    );
    final availableItems = items
        .where((faq) => visibleFeatureIds.contains(faq.featureId))
        .toList(growable: false);
    final canReplayTour = role != null;
    final normalizedQuery = normalizeHelpSearch(_query);
    final filtered = availableItems.where((faq) {
      final searchable = normalizeHelpSearch(
        '${faq.category} ${faq.question} ${faq.answer}',
      );
      return searchable.contains(normalizedQuery);
    }).toList(growable: false);

    final categories = <String, List<HelpFaq>>{};
    for (final faq in filtered) {
      categories.putIfAbsent(faq.category, () => []).add(faq);
    }

    return Scaffold(
      appBar: (GoRouter.maybeOf(context) != null &&
              GoRouterState.of(context).pathParameters.containsKey('serviceId'))
          ? null
          : AppBar(
              title: const Text('مركز المساعدة'),
              leading: IconButton(
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/session');
                  }
                },
              ),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 32),
            children: [
              if (canReplayTour) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TourTarget(
                    id: HelpTourIds.replayToursButton,
                    child: OutlinedButton.icon(
                      key: const Key('help_replay_tour_button'),
                      onPressed: () async {
                        final prefs = await SharedPreferences.getInstance();
                        if (!context.mounted) return;
                        final tourPreferences = TourPreferences(prefs);
                        await tourPreferences.clearAllSeenTours();
                        if (!context.mounted) return;
                        await tourPreferences.requestReplayNextTour();
                        if (!context.mounted) return;
                        final serviceId = servantProfile.value?.serviceId;
                        context.go(serviceId == null
                            ? '/session'
                            : '/service/$serviceId/dashboard');
                      },
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('إعادة الجولة التعريفية'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Text('اختر فئة من الأسئلة الشائعة أو استخدم البحث للوصول إلى دليل الميزة المطلوبة.'),
              const SizedBox(height: 16),
              TourTarget(
                id: HelpTourIds.searchField,
                child: TextField(
                  key: const Key('help_search_field'),
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: 'ابحث في الأسئلة الشائعة...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'مسح البحث',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('لا توجد نتائج مطابقة للبحث.')),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TourTarget(
                    id: HelpTourIds.faqList,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'أدلة الميزات',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text('إرشادات مرتبة حسب الشاشات والميزات المتاحة لدورك.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in categories.entries) ...[
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 4,
                    bottom: 8,
                    top: 8,
                  ),
                  child: Text(
                    entry.key,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Card(
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var index = 0; index < entry.value.length; index++) ...[
                        if (index > 0) const Divider(height: 1),
                        ExpansionTile(
                          key: Key('faq_${entry.value[index].id}'),
                          initiallyExpanded:
                              widget.initialFaqId == entry.value[index].id,
                          tilePadding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 16,
                          ),
                          childrenPadding:
                              const EdgeInsetsDirectional.fromSTEB(
                                16,
                                0,
                                16,
                                16,
                              ),
                          title: Text(
                            entry.value[index].question,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                entry.value[index].answer,
                                textAlign: TextAlign.start,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
