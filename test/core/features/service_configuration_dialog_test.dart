import 'package:church_service_management_system/core/features/service_feature.dart';
import 'package:church_service_management_system/features/attendance/attendance_module.dart';
import 'package:church_service_management_system/features/auth/presentation/system_admin_home_page.dart';
import 'package:church_service_management_system/features/export/export_module.dart';
import 'package:church_service_management_system/features/follow_up/follow_up_module.dart';
import 'package:church_service_management_system/features/points_store/points_store_module.dart';
import 'package:church_service_management_system/features/reports/reports_module.dart';
import 'package:church_service_management_system/features/spiritual_notebook/spiritual_notebook_module.dart';
import 'package:church_service_management_system/features/weekly_prep/weekly_prep_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _registry = ServiceFeatureRegistry([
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

const _allEnabled = <String, bool>{
  'attendance': true,
  'follow_up': true,
  'reports': true,
  'weekly_prep': true,
  'spiritual_notebook': true,
  'export': true,
  'graduation': true,
  'points_store': true,
  'pos': true,
  'season_reset': true,
};

void main() {
  Future<void> openDialog(
    WidgetTester tester, {
    required Future<void> Function(
      String name,
      String church,
      Map<String, bool> features,
    ) onSave,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceFeatureRegistryProvider.overrideWithValue(_registry),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => ServiceConfigurationDialog(
                    initialName: 'خدمة الاختبار',
                    initialChurch: 'كنيسة الاختبار',
                    initialFeatures: _allEnabled,
                    onSave: onSave,
                  ),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
  }

  testWidgets('dialog shows Arabic module switches and blocks invalid dependencies', (
    tester,
  ) async {
    var saveCalled = false;
    await openDialog(
      tester,
      onSave: (_, _, _) async {
        saveCalled = true;
      },
    );

    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();

    expect(find.text('الوحدات'), findsOneWidget);
    expect(find.byKey(const Key('service_feature_attendance')), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(
        find.byKey(const Key('service_feature_attendance')),
      ).value,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('service_feature_attendance')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('service_feature_points_store')), findsOneWidget);
    await tester.tap(find.text('إنشاء'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('service_feature_save_error')), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(find.text('الوحدات'), findsOneWidget);
    expect(saveCalled, isFalse);
  });

  testWidgets('dialog remains open and shows an Arabic error when save fails', (
    tester,
  ) async {
    await openDialog(
      tester,
      onSave: (_, _, _) async {
        throw StateError('simulated RPC failure');
      },
    );

    await tester.tap(find.text('إنشاء'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('service_feature_save_error')), findsOneWidget);
    expect(
      find.text('تعذر حفظ إعدادات وحدات الخدمة. تحقق من الاتصال وحاول مرة أخرى.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(find.text('الوحدات'), findsOneWidget);
  });
}
