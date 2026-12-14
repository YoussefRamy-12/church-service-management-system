import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/features/help/help_content.dart';
import 'package:church_service_management_system/features/help/help_page.dart';

void main() {
  group('Help FAQ role filtering', () {
    test('shows shared and matching role FAQs only', () {
      final leaderFaqs = helpFaqsForRole('overall_leader');
      expect(leaderFaqs.any((faq) => faq.id == 'login'), isTrue);
      expect(leaderFaqs.any((faq) => faq.id == 'ol-dashboard'), isTrue);
      expect(leaderFaqs.any((faq) => faq.id == 'cs-class'), isFalse);
      expect(leaderFaqs.where((faq) => faq.roles.isNotEmpty).length, 8);
      expect(helpFaqsForRole('class_servant').any((faq) => faq.id == 'ol-dashboard'), isFalse);
      expect(helpFaqsForRole('overall_helper').where((faq) => faq.roles.isNotEmpty).length, 8);
      expect(helpFaqsForRole('stage_leader').where((faq) => faq.roles.isNotEmpty).length, 8);
      expect(helpFaqsForRole('class_servant').where((faq) => faq.roles.isNotEmpty).length, 8);
    });

    test('unknown and super-admin identities receive shared FAQs only', () {
      final visible = helpFaqsForRole(null);
      expect(visible.every((faq) => faq.roles.isEmpty), isTrue);
    });
  });

  test('Arabic normalization handles yaa and taa marbuta variants', () {
    expect(normalizeHelpSearch('مدرسة'), normalizeHelpSearch('مدرسه'));
    expect(normalizeHelpSearch('على'), normalizeHelpSearch('علي'));
  });

  group('Help page widgets', () {
    Future<void> pumpHelpPage(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            helpFaqsProvider.overrideWith((ref) async => helpFaqsForRole('overall_leader')),
          ],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HelpPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('search ignores tashkeel and Arabic letter variants', (tester) async {
      await pumpHelpPage(tester);
      await tester.enterText(find.byKey(const Key('help_search_field')), 'كيف اسجل الدخول');
      await tester.pumpAndSettle();

      expect(find.text('كيف أسجّل الدخول إلى النظام؟'), findsOneWidget);
      expect(find.text('كيف أغيّر لغة واجهة النظام؟'), findsNothing);
    });

    testWidgets('FAQ expands and collapses on tap', (tester) async {
      await pumpHelpPage(tester);
      final tile = find.byKey(const Key('faq_login'));
      expect(tile, findsOneWidget);
      expect(find.textContaining('هذه إجابة تجريبية قابلة للتعديل'), findsNothing);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.textContaining('أدخل البريد الإلكتروني'), findsOneWidget);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.textContaining('أدخل البريد الإلكتروني'), findsNothing);
    });
  });
}
