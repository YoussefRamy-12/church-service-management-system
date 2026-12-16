import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/help/help_content.dart';
import 'package:church_service_management_system/features/help/help_page.dart';
import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/core/features/service_features_provider.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/export/export_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';
import 'package:church_service_management_system/features/weekly_prep/weekly_prep_module.dart';
import 'package:church_service_management_system/features/auth/domain/entities/servant_profile.dart';
import 'package:church_service_management_system/features/auth/presentation/auth_providers.dart';

const _featureRegistry = ServiceFeatureRegistry([
  attendanceFeature,
  followUpFeature,
  reportsFeature,
  weeklyPrepFeature,
  spiritualNotebookFeature,
  exportFeature,
  graduationFeature,
  pointsStoreFeature,
  pointsPosFeature,
  seasonResetFeature,
]);

void main() {
  test('legacy leader/helper aliases retain their canonical help feature IDs', () {
    final flags = ServiceFeatureSnapshot(
      values: {
        for (final feature in _featureRegistry.features) feature.key: true,
      },
    );
    expect(
      visibleHelpFeatureIdsForRole('leader', _featureRegistry, flags),
      visibleHelpFeatureIdsForRole('overall_leader', _featureRegistry, flags),
    );
    expect(
      visibleHelpFeatureIdsForRole('helper', _featureRegistry, flags),
      visibleHelpFeatureIdsForRole('overall_helper', _featureRegistry, flags),
    );
  });

  test('role filtering returns shared and role-specific Arabic FAQs only', () {
    for (final role in ['overall_leader','overall_helper','stage_leader','class_leader','class_servant']) {
      final items = helpFaqsForRole(role);
      expect(items, isNotEmpty, reason: role);
      expect(items.any((faq) => faq.featureId == 'login'), isTrue, reason: role);
      expect(items.any((faq) => faq.featureId == 'sync'), isTrue, reason: role);
      expect(items.any((faq) => faq.featureId == 'students'), isTrue, reason: role);
      expect(items.every((faq) => faq.question.isNotEmpty && faq.answer.isNotEmpty), isTrue);
    }
    expect(helpFaqsForRole('class_servant').any((faq) => faq.id.startsWith('cl-')), isFalse);
    expect(helpFaqsForRole('class_leader').any((faq) => faq.id.startsWith('cs-')), isFalse);
    expect(helpFaqsForRole('class_leader').any((faq) => faq.id.startsWith('ol-') || faq.id.startsWith('oh-') || faq.id.startsWith('sl-')), isFalse);
    expect(helpFaqsForRole('class_servant').any((faq) => faq.id == 'ol-service-settings'), isFalse);
    expect(helpFaqsForRole('stage_leader').any((faq) => faq.id == 'ol-servants'), isFalse);
    expect(helpFaqsForRole('overall_helper').any((faq) => faq.id == 'ol-service-settings'), isFalse);
    expect(helpFaqsForRole(null).every((faq) => faq.id.startsWith('shared-')), isTrue);
  });

  test('Arabic normalization handles yaa and taa marbuta variants', () {
    expect(normalizeHelpSearch('مدرسة'), normalizeHelpSearch('مدرسه'));
    expect(normalizeHelpSearch('على'), normalizeHelpSearch('علي'));
  });

  testWidgets('service help hides FAQ entries for disabled modules', (tester) async {
    const roleProfile = ServantProfile(
      id: 'servant-1',
      authUserId: 'user-1',
      serviceId: 'service-1',
      name: 'خادم الاختبار',
      role: 'overall_leader',
      accountStatus: 'active',
    );
    final disabledNotebookFaq = helpFaqsForRole('overall_leader')
        .firstWhere((faq) => faq.featureId == 'spiritual_notebook');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceFeatureRegistryProvider.overrideWithValue(_featureRegistry),
          serviceFeaturesProvider.overrideWith(
            (ref, serviceId) => Stream.value(
              ServiceFeatureSnapshot(values: {
                'attendance': false,
                'follow_up': false,
                'reports': false,
                'weekly_prep': false,
                'spiritual_notebook': false,
                'export': false,
                'graduation': false,
                'points_store': false,
                'pos': false,
                'season_reset': false,
              }),
            ),
          ),
          currentServantProfileProvider.overrideWith((ref) async => roleProfile),
          helpFaqsProvider.overrideWith((ref) => helpFaqsForRole('overall_leader')),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HelpPage(serviceId: 'service-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(disabledNotebookFaq.question), findsNothing);
    expect(find.byKey(const Key('faq_shared-login')), findsOneWidget);
  });

  group('Help page widgets', () {
    Future<void> pumpHelpPage(WidgetTester tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [helpFaqsProvider.overrideWith((ref) => helpFaqsForRole('overall_leader'))],
        child: const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: HelpPage())),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('search ignores tashkeel and Arabic letter variants', (tester) async {
      await pumpHelpPage(tester);
      await tester.enterText(find.byKey(const Key('help_search_field')), 'كيف اسجل الدخول');
      await tester.pumpAndSettle();
      expect(find.text('كيف أسجّل الدخول إلى النظام؟'), findsOneWidget);
      expect(find.text('كيف أراجع النوتة الروحية؟'), findsNothing);
    });

    testWidgets('FAQ expands and collapses on tap', (tester) async {
      await pumpHelpPage(tester);
      final tile = find.byKey(const Key('faq_shared-login'));
      expect(tile, findsOneWidget);
      await tester.tap(find.text('كيف أسجّل الدخول إلى النظام؟'));
      await tester.pumpAndSettle();
      expect(find.textContaining('البريد الإلكتروني وكلمة المرور'), findsOneWidget);
      await tester.tap(find.text('كيف أسجّل الدخول إلى النظام؟'));
      await tester.pumpAndSettle();
      expect(find.textContaining('البريد الإلكتروني وكلمة المرور'), findsNothing);
    });
  });
}
