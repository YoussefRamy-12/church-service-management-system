import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/help/help_content.dart';
import 'package:church_service_management_system/features/help/help_page.dart';

void main() {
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
