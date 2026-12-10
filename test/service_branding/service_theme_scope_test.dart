import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:church_service_management_system/app/design/app_theme.dart';
import 'package:church_service_management_system/app/design/service_theme_factory.dart';
import 'package:church_service_management_system/app/design/service_theme_scope.dart';
import 'package:church_service_management_system/app/theme.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';
import 'package:church_service_management_system/features/service/presentation/service_providers.dart';

ServiceThemeBranding _branding(Service service) => (
  serviceId: service.id,
  name: service.name,
  logoPath: service.logoPath,
  logoVersion: service.logoVersion,
  primaryColor: service.primaryColor,
  secondaryColor: service.secondaryColor,
  accentColor: service.accentColor,
);

Service _service(
  String id, {
  String? primary,
  String? secondary,
  String? accent,
}) => Service(
  id: id,
  name: 'خدمة $id',
  churchName: 'كنيسة الاختبار',
  meetingStartTime: '15:00',
  primaryColor: primary,
  secondaryColor: secondary,
  accentColor: accent,
);

class _LightThemeModeNotifier extends ThemeModeNotifier {
  @override
  ThemeMode build() => ThemeMode.light;
}

class _DarkThemeModeNotifier extends ThemeModeNotifier {
  @override
  ThemeMode build() => ThemeMode.dark;
}

class _ThemeProbe extends StatelessWidget {
  const _ThemeProbe();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = ServiceThemeFactory.toHex(theme.colorScheme.primary);
    final appBarColor = ServiceThemeFactory.toHex(
      theme.appBarTheme.backgroundColor ?? theme.colorScheme.surface,
    );
    final buttonColor = ServiceThemeFactory.toHex(
      theme.filledButtonTheme.style?.backgroundColor?.resolve({}) ??
          theme.colorScheme.primary,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('عنوان الخدمة')),
      body: Column(
        children: [
          Text(primary, key: const Key('scope_primary')),
          Text(appBarColor, key: const Key('scope_app_bar')),
          Text(buttonColor, key: const Key('scope_button')),
          Text(
            ServiceThemeFactory.toHex(theme.colorScheme.secondary),
            key: const Key('scope_secondary'),
          ),
          Text(
            ServiceThemeFactory.toHex(theme.colorScheme.error),
            key: const Key('scope_error'),
          ),
          Text(
            ServiceThemeFactory.toHex(AppColors.of(context).present.foreground),
            key: const Key('scope_present'),
          ),
          FilledButton(
            key: const Key('open_dialog'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                content: Text(
                  ServiceThemeFactory.toHex(
                    Theme.of(dialogContext).colorScheme.primary,
                  ),
                  key: const Key('dialog_theme_primary'),
                ),
              ),
            ),
            child: const Text('حوار'),
          ),
          FilledButton(
            key: const Key('open_sheet'),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              useRootNavigator: true,
              builder: (sheetContext) => SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    ServiceThemeFactory.toHex(
                      Theme.of(sheetContext).colorScheme.primary,
                    ),
                    key: const Key('sheet_theme_primary'),
                  ),
                ),
              ),
            ),
            child: const Text('نافذة سفلية'),
          ),
          PopupMenuButton<String>(
            key: const Key('open_popup'),
            useRootNavigator: true,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'service',
                child: Text(
                  ServiceThemeFactory.toHex(
                    Theme.of(context).colorScheme.primary,
                  ),
                  key: const Key('popup_theme_primary'),
                ),
              ),
            ],
            child: const Text('قائمة'),
          ),
          FilledButton(
            key: const Key('open_date_picker'),
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 1, 1),
              firstDate: DateTime(2020, 1, 1),
              lastDate: DateTime(2030, 12, 31),
            ),
            child: const Text('تاريخ'),
          ),
          FilledButton(
            key: const Key('open_time_picker'),
            onPressed: () => showTimePicker(
              context: context,
              initialTime: const TimeOfDay(hour: 15, minute: 0),
            ),
            child: const Text('وقت'),
          ),
          FilledButton(
            key: const Key('open_snackbar'),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('إشعار الاختبار')),
            ),
            child: const Text('إشعار'),
          ),
        ],
      ),
    );
  }
}

GoRouter _router() => GoRouter(
  initialLocation: '/service/one/dashboard',
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const Scaffold(
        body: Text('login'),
      ),
    ),
    GoRoute(
      path: '/service/:serviceId',
      builder: (context, state) => const Scaffold(body: Text('service')),
      routes: [
        ShellRoute(
          builder: (context, state, child) =>
              ServiceThemeScope(child: child),
          routes: [
            GoRoute(
              path: 'dashboard',
              builder: (context, state) => const _ThemeProbe(),
            ),
          ],
        ),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  required GoRouter router,
  required List<Object?> overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp.router(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saved branding themes app bar and filled button in light mode', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(find.text('#2457A6'), findsNWidgets(3));
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_app_bar'))).data,
      '#2457A6',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_button'))).data,
      '#2457A6',
    );
    router.dispose();
  });

  testWidgets('saved branding themes app bar and filled button in dark mode', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_DarkThemeModeNotifier.new),
      ],
    );

    expect(find.text('#2457A6'), findsNWidgets(3));
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_app_bar'))).data,
      '#2457A6',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_button'))).data,
      '#2457A6',
    );
    router.dispose();
  });

  testWidgets('service without saved colors keeps the exact default theme', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      ServiceThemeFactory.toHex(AppTheme.light.colorScheme.primary),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_app_bar'))).data,
      ServiceThemeFactory.toHex(
        AppTheme.light.appBarTheme.backgroundColor ??
            AppTheme.light.colorScheme.surface,
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_error'))).data,
      ServiceThemeFactory.toHex(AppTheme.light.colorScheme.error),
    );
    router.dispose();
  });

  testWidgets('partial palette falls back per missing color', (tester) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    final expected = ServiceThemeFactory.buildColorScheme(
      primary: const Color(0xFF2457A6),
      brightness: Brightness.light,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      ServiceThemeFactory.toHex(expected.primary),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_secondary'))).data,
      ServiceThemeFactory.toHex(expected.secondary),
    );
    router.dispose();
  });

  testWidgets('theme rebuilds when cached branding stream emits a change', (
    tester,
  ) async {
    final controller = StreamController<ServiceThemeBranding?>.broadcast();
    addTearDown(controller.close);
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => controller.stream,
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      ServiceThemeFactory.toHex(AppTheme.light.colorScheme.primary),
    );
    controller.add(_branding(_service('one', primary: '#2457A6')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      '#2457A6',
    );
    router.dispose();
  });

  testWidgets('switching services never carries the previous palette', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        serviceThemeBrandingProvider('two').overrideWith(
          (ref) => Stream.value(_branding(_service('two', primary: '#8A3C72'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      '#2457A6',
    );
    router.go('/service/two/dashboard');
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      '#8A3C72',
    );
    router.dispose();
  });

  testWidgets('semantic colors remain unchanged under service branding', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('scope_error'))).data,
      ServiceThemeFactory.toHex(AppTheme.light.colorScheme.error),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('scope_present'))).data,
      ServiceThemeFactory.toHex(AppColors.light.present.foreground),
    );
    router.dispose();
  });

  testWidgets('root dialogs and bottom sheets capture the service theme', (
    tester,
  ) async {
    const primary = '#2457A6';
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: primary))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    await tester.tap(find.byKey(const Key('open_dialog')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('dialog_theme_primary'))).data,
      primary,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('sheet_theme_primary'))).data,
      primary,
    );
    router.dispose();
  });

  testWidgets('popup menus and date/time pickers inherit service theme', (
    tester,
  ) async {
    const primary = '#2457A6';
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: primary))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    await tester.tap(find.byKey(const Key('open_popup')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('popup_theme_primary'))).data,
      primary,
    );
    Navigator.of(tester.element(find.byKey(const Key('popup_theme_primary')))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_date_picker')));
    await tester.pumpAndSettle();
    final dateDialog = find.byType(DatePickerDialog);
    expect(dateDialog, findsOneWidget);
    expect(
      Theme.of(tester.element(dateDialog)).colorScheme.primary,
      const Color(0xFF2457A6),
    );
    Navigator.of(tester.element(dateDialog)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_time_picker')));
    await tester.pumpAndSettle();
    final timeDialog = find.byType(TimePickerDialog);
    expect(timeDialog, findsOneWidget);
    expect(
      Theme.of(tester.element(timeDialog)).colorScheme.primary,
      const Color(0xFF2457A6),
    );
    router.dispose();
  });

  testWidgets('snackbars are rendered inside the themed service scaffold', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    await tester.tap(find.byKey(const Key('open_snackbar')));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(SnackBar))).colorScheme.primary,
      const Color(0xFF2457A6),
    );
    router.dispose();
  });

  testWidgets('routes outside service subtree retain default theme', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    router.go('/login');
    await tester.pumpAndSettle();
    expect(find.text('login'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('login'))).colorScheme.primary,
      AppTheme.light.colorScheme.primary,
    );
    router.dispose();
  });

  testWidgets('cached offline branding is used without a remote wait', (
    tester,
  ) async {
    final router = _router();
    await _pump(
      tester,
      router: router,
      overrides: [
        serviceThemeBrandingProvider('one').overrideWith(
          (ref) => Stream.value(_branding(_service('one', primary: '#2457A6'))),
        ),
        themeModeProvider.overrideWith(_LightThemeModeNotifier.new),
      ],
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('scope_primary'))).data,
      '#2457A6',
    );
    router.dispose();
  });
}
