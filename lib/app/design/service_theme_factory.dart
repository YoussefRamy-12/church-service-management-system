import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_theme.dart';
import '../../features/service/domain/validators/hex_color_validator.dart';

/// Shared service palette logic. Kept independent from the app-wide theme.
abstract final class ServiceThemeFactory {
  static const onSecondaryText = Color(0xFF0D1B2A);
  static const onPrimaryText = Color(0xFFFFFFFF);
  static const _darkText = onSecondaryText;
  static const _lightText = onPrimaryText;
  static const _defaultAccentLight = Color(0xFF0F766E);
  static const _defaultAccentDark = Color(0xFF5EEAD4);

  static ColorScheme buildColorScheme({
    Color? primary,
    Color? secondary,
    Color? accent,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? AppTheme.dark.colorScheme : AppTheme.light.colorScheme;
    final resolvedPrimary = ensureContrast(
      primary ?? (isDark ? AppDesignColors.darkPrimary : AppDesignColors.primary),
      _lightText,
    );
    final resolvedSecondary = ensureContrast(
      secondary ?? (isDark ? AppDesignColors.darkGold : AppDesignColors.lightGold),
      _darkText,
    );
    final resolvedAccent = ensureContrast(
      accent ?? (isDark ? _defaultAccentDark : _defaultAccentLight),
      _lightText,
    );
    final primaryTones = ColorScheme.fromSeed(
      seedColor: resolvedPrimary,
      brightness: brightness,
    );
    final secondaryTones = ColorScheme.fromSeed(
      seedColor: resolvedSecondary,
      brightness: brightness,
    );
    final accentTones = ColorScheme.fromSeed(
      seedColor: resolvedAccent,
      brightness: brightness,
    );

    return base.copyWith(
      primary: resolvedPrimary,
      onPrimary: _lightText,
      primaryContainer: primaryTones.primaryContainer,
      onPrimaryContainer: primaryTones.onPrimaryContainer,
      primaryFixed: primaryTones.primaryFixed,
      primaryFixedDim: primaryTones.primaryFixedDim,
      onPrimaryFixed: primaryTones.onPrimaryFixed,
      onPrimaryFixedVariant: primaryTones.onPrimaryFixedVariant,
      secondary: resolvedSecondary,
      onSecondary: _darkText,
      secondaryContainer: secondaryTones.secondaryContainer,
      onSecondaryContainer: secondaryTones.onSecondaryContainer,
      secondaryFixed: secondaryTones.secondaryFixed,
      secondaryFixedDim: secondaryTones.secondaryFixedDim,
      onSecondaryFixed: secondaryTones.onSecondaryFixed,
      onSecondaryFixedVariant: secondaryTones.onSecondaryFixedVariant,
      tertiary: resolvedAccent,
      onTertiary: _lightText,
      tertiaryContainer: accentTones.tertiaryContainer,
      onTertiaryContainer: accentTones.onTertiaryContainer,
      tertiaryFixed: accentTones.tertiaryFixed,
      tertiaryFixedDim: accentTones.tertiaryFixedDim,
      onTertiaryFixed: accentTones.onTertiaryFixed,
      onTertiaryFixedVariant: accentTones.onTertiaryFixedVariant,
      inversePrimary: primaryTones.inversePrimary,
      surfaceTint: resolvedPrimary,
    );
  }

  static double contrastRatio(Color foreground, Color background) {
    final first = foreground.computeLuminance();
    final second = background.computeLuminance();
    final lighter = first > second ? first : second;
    final darker = first > second ? second : first;
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Finds the smallest HSL-lightness movement that satisfies WCAG AA.
  static Color ensureContrast(
    Color background,
    Color foreground, {
    double minimumRatio = 4.5,
  }) {
    if (contrastRatio(foreground, background) >= minimumRatio) return background;
    final hsl = HSLColor.fromColor(background);
    Color? best;
    var bestDelta = double.infinity;
    for (var step = 1; step <= 1000; step++) {
      final delta = step / 1000;
      for (final direction in const [-1.0, 1.0]) {
        final lightness = (hsl.lightness + delta * direction).clamp(0.0, 1.0).toDouble();
        final candidate = hsl.withLightness(lightness).toColor();
        if (contrastRatio(foreground, candidate) >= minimumRatio) {
          final actualDelta = (lightness - hsl.lightness).abs();
          if (actualDelta < bestDelta) {
            best = candidate;
            bestDelta = actualDelta;
          }
        }
      }
      if (best != null) return best;
    }
    return best ?? background;
  }

  static bool passesTextContrast(Color color) =>
      contrastRatio(_lightText, color) >= 4.5 ||
      contrastRatio(_darkText, color) >= 4.5;

  static Color textColorOn(Color color) =>
      contrastRatio(_lightText, color) >= contrastRatio(_darkText, color)
          ? _lightText
          : _darkText;

  static String toHex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  static Color? fromHex(String? value) {
    final normalized = HexColorValidator.normalizeOptional(value);
    if (normalized == null) return null;
    return Color(int.parse(normalized.substring(1), radix: 16) | 0xFF000000);
  }

  static String? normalizeHex(String? value) {
    if (value == null || !HexColorValidator.isValid(value)) return null;
    return HexColorValidator.normalizeOptional(value);
  }
}
