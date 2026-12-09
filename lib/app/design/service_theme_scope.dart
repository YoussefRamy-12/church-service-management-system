import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../theme.dart';
import '../../features/service/domain/entities/service.dart';
import '../../features/service/presentation/service_providers.dart';
import 'app_theme.dart';
import 'service_theme_factory.dart';

/// Applies branding only within a /service/:serviceId route subtree.
///
/// Cached service data is emitted before a remote refresh. Until the first
/// cached value is available, the canonical app theme remains in place.
class ServiceThemeScope extends ConsumerWidget {
  const ServiceThemeScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serviceId = GoRouterState.of(context).pathParameters['serviceId'];
    if (serviceId == null || serviceId.isEmpty) return child;

    final branding = ref.watch(serviceThemeBrandingProvider(serviceId));
    final mode = ref.watch(themeModeProvider);
    final systemBrightness = MediaQuery.platformBrightnessOf(context);
    final brightness = switch (mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => systemBrightness,
    };
    final service = branding.hasValue ? branding.value : null;

    return Theme(
      data: _themeFor(service, brightness),
      child: child,
    );
  }

  ThemeData _themeFor(Service? service, Brightness brightness) {
    final base = brightness == Brightness.dark ? AppTheme.dark : AppTheme.light;
    if (service == null ||
        (service.primaryColor == null &&
            service.secondaryColor == null &&
            service.accentColor == null)) {
      // Preserve existing pixels and widget defaults when branding is absent.
      return base;
    }

    final scheme = ServiceThemeFactory.buildColorScheme(
      primary: ServiceThemeFactory.fromHex(service.primaryColor),
      secondary: ServiceThemeFactory.fromHex(service.secondaryColor),
      accent: ServiceThemeFactory.fromHex(service.accentColor),
      brightness: brightness,
    );

    return base.copyWith(
      colorScheme: scheme,
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        iconTheme: IconThemeData(color: scheme.onPrimary),
        actionsIconTheme: IconThemeData(color: scheme.onPrimary),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: scheme.onPrimary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          backgroundColor: WidgetStatePropertyAll(scheme.primary),
          foregroundColor: WidgetStatePropertyAll(scheme.onPrimary),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style?.copyWith(
          foregroundColor: WidgetStatePropertyAll(scheme.primary),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style?.copyWith(
          foregroundColor: WidgetStatePropertyAll(scheme.primary),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        indicatorColor: scheme.primaryContainer,
      ),
      floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
      ),
      tabBarTheme: base.tabBarTheme.copyWith(
        indicatorColor: scheme.primary,
        labelColor: scheme.primary,
      ),
    );
  }
}
