import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/app/design/app_theme.dart';
import 'package:church_service_management_system/app/design/logo_palette_extractor.dart';
import 'package:church_service_management_system/app/design/service_theme_factory.dart';

Uint8List rgba(List<Color> colors) => Uint8List.fromList([
  for (final color in colors)
    ...[
      (color.r * 255).round(),
      (color.g * 255).round(),
      (color.b * 255).round(),
      (color.a * 255).round(),
    ],
]);

Future<Uint8List> _solidPng(Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 32, 32),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(32, 32);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('ServiceThemeFactory', () {
    test('computes WCAG contrast ratio', () {
      expect(
        ServiceThemeFactory.contrastRatio(Colors.black, Colors.white),
        closeTo(21, 0.01),
      );
    });

    test('minimally adjusts lightness to meet 4.5:1', () {
      const background = Color(0xFFB8B8B8);
      final adjusted = ServiceThemeFactory.ensureContrast(
        background,
        Colors.white,
      );
      expect(
        ServiceThemeFactory.contrastRatio(Colors.white, adjusted),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        HSLColor.fromColor(adjusted).lightness,
        lessThan(HSLColor.fromColor(background).lightness),
      );
    });

    test('auto-fix reaches WCAG AA at both lightness extremes', () {
      final darkened = ServiceThemeFactory.ensureContrast(
        Colors.white,
        Colors.white,
      );
      final lightened = ServiceThemeFactory.ensureContrast(
        Colors.black,
        Colors.white,
      );

      expect(
        ServiceThemeFactory.contrastRatio(Colors.white, darkened),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ServiceThemeFactory.contrastRatio(Colors.white, lightened),
        greaterThanOrEqualTo(4.5),
      );
      expect(darkened.computeLuminance(), lessThan(1));
      expect(lightened.computeLuminance(), greaterThan(0));
    });

    test('builds light and dark schemes with contrast-safe foregrounds', () {
      for (final brightness in Brightness.values) {
        final scheme = ServiceThemeFactory.buildColorScheme(
          primary: const Color(0xFF8299BB),
          secondary: const Color(0xFFB6A7A0),
          accent: const Color(0xFF6A8C88),
          brightness: brightness,
        );
        expect(
          ServiceThemeFactory.contrastRatio(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ServiceThemeFactory.contrastRatio(scheme.onSecondary, scheme.secondary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ServiceThemeFactory.contrastRatio(scheme.onTertiary, scheme.tertiary),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('uses Warm Navy fallbacks and preserves semantic error colors', () {
      final light = ServiceThemeFactory.buildColorScheme(
        brightness: Brightness.light,
      );
      final dark = ServiceThemeFactory.buildColorScheme(
        brightness: Brightness.dark,
      );
      expect(light.primary, AppTheme.light.colorScheme.primary);
      expect(light.error, AppTheme.light.colorScheme.error);
      expect(light.errorContainer, AppTheme.light.colorScheme.errorContainer);
      expect(light.onError, AppTheme.light.colorScheme.onError);
      expect(dark.error, AppTheme.dark.colorScheme.error);
      expect(dark.errorContainer, AppTheme.dark.colorScheme.errorContainer);
      expect(dark.onError, AppTheme.dark.colorScheme.onError);
    });

    test('normalizes HEX through the existing validator', () {
      expect(ServiceThemeFactory.normalizeHex('#a1b2c3'), '#A1B2C3');
      expect(ServiceThemeFactory.fromHex('#a1b2c3'), const Color(0xFFA1B2C3));
      expect(() => ServiceThemeFactory.fromHex('red'), throwsFormatException);
    });
  });

  group('LogoPaletteExtractor pixel filtering', () {
    test('extract decodes logo bytes through Flutter Material 3', () async {
      final bytes = await _solidPng(const Color(0xFF173A72));
      final suggestions = await LogoPaletteExtractor.extract(bytes).timeout(
        const Duration(seconds: 30),
      );
      expect(suggestions, hasLength(3));
      expect(suggestions.any((s) => s.label == 'اقتراح Material 3'), isTrue);
      for (final suggestion in suggestions) {
        expect(
          ServiceThemeFactory.contrastRatio(
            Colors.white,
            suggestion.primary,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ServiceThemeFactory.contrastRatio(
            const Color(0xFF0D1B2A),
            suggestion.secondary,
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('ranks a solid navy logo', () {
      final colors = LogoPaletteExtractor.rankUsableColors(
        rgba(List.filled(40, const Color(0xFF123A78))),
      );
      expect(colors, hasLength(1));
      expect(colors.single.computeLuminance(), lessThan(0.2));
    });

    test('ignores white background and retains its colored shape', () {
      final pixels = [
        ...List.filled(90, Colors.white),
        ...List.filled(10, const Color(0xFFB3263E)),
      ];
      final colors = LogoPaletteExtractor.rankUsableColors(rgba(pixels));
      expect(colors, hasLength(1));
      expect(colors.single.r, greaterThan(colors.single.b));
    });

    test('fully transparent image falls back to Warm Navy only', () {
      const transparent = Colors.transparent;
      final suggestions = LogoPaletteExtractor.suggestionsFromRgba(
        rgba(List.filled(20, transparent)),
      );
      expect(suggestions, hasLength(1));
      expect(suggestions.single.isDefault, isTrue);
      expect(suggestions.single.primary, const Color(0xFF00236F));
    });

    test('grayscale logo falls back because it has no usable chroma', () {
      final suggestions = LogoPaletteExtractor.suggestionsFromRgba(
        rgba(List.filled(20, const Color(0xFF777777))),
      );
      expect(suggestions, hasLength(1));
      expect(suggestions.single.isDefault, isTrue);
    });

    test('suggestions are distinct and meet contrast on primary/secondary', () {
      final suggestions = LogoPaletteExtractor.suggestionsFromRgba(
        rgba(List.filled(40, const Color(0xFF173A72))),
      );
      expect(suggestions, hasLength(3));
      expect(
        suggestions.map((s) => s.secondary).toSet().length,
        greaterThan(1),
      );
      for (final suggestion in suggestions) {
        expect(
          ServiceThemeFactory.contrastRatio(
            Colors.white,
            ServiceThemeFactory.ensureContrast(suggestion.primary, Colors.white),
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ServiceThemeFactory.contrastRatio(
            const Color(0xFF0D1B2A),
            suggestion.secondary,
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });
}
