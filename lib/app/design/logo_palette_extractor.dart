import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'service_theme_factory.dart';

@immutable
class ServicePaletteSuggestion {
  const ServicePaletteSuggestion({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.label,
    this.isDefault = false,
  });

  final Color primary;
  final Color secondary;
  final Color accent;
  final String label;
  final bool isDefault;
}

/// Bounded logo sampler and small RGB-bin quantizer. The codec downsamples
/// before reading pixels, so large source images do not create large Dart loops.
abstract final class LogoPaletteExtractor {
  static const _sampleSize = 96;

  static Future<List<ServicePaletteSuggestion>> extract(Uint8List bytes) async {
    if (bytes.isEmpty) throw const FormatException('empty-image');
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: _sampleSize,
      targetHeight: _sampleSize,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (data == null) throw const FormatException('undecodable-image');
        return suggestionsFromRgba(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  /// Exposed separately to make filtering and ranking deterministic in tests.
  static List<Color> rankUsableColors(Uint8List rgba) {
    if (rgba.length % 4 != 0) throw ArgumentError('RGBA byte count must be divisible by 4.');
    final bins = <int, _ColorBin>{};
    for (var i = 0; i < rgba.length; i += 4) {
      final alpha = rgba[i + 3];
      if (alpha < 160) continue;
      final red = rgba[i];
      final green = rgba[i + 1];
      final blue = rgba[i + 2];
      final maxChannel = [red, green, blue].reduce((a, b) => a > b ? a : b);
      final minChannel = [red, green, blue].reduce((a, b) => a < b ? a : b);
      final chroma = maxChannel - minChannel;
      if (chroma < 34) continue;
      final luminance = (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255;
      if (luminance > 0.93 || luminance < 0.035) continue;

      final key = ((red >> 3) << 10) | ((green >> 3) << 5) | (blue >> 3);
      final bin = bins.putIfAbsent(key, _ColorBin.new);
      bin.red += red;
      bin.green += green;
      bin.blue += blue;
      bin.count++;
    }

    final ranked = bins.values.toList()
      ..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        if (byCount != 0) return byCount;
        return b.chroma.compareTo(a.chroma);
      });
    return ranked.take(8).map((bin) => Color.fromARGB(
      255,
      (bin.red / bin.count).round(),
      (bin.green / bin.count).round(),
      (bin.blue / bin.count).round(),
    )).toList(growable: false);
  }

  static List<ServicePaletteSuggestion> suggestionsFromRgba(Uint8List rgba) {
    final ranked = rankUsableColors(rgba);
    if (ranked.isEmpty) return [warmNavySuggestion];
    final suggestions = <ServicePaletteSuggestion>[];
    for (var index = 0; index < 3; index++) {
      final seed = ranked[index % ranked.length];
      final hsl = HSLColor.fromColor(seed);
      final secondarySeed = ranked.length > 1
          ? ranked[(index + 1) % ranked.length]
          : hsl.withHue((hsl.hue + 42 + index * 9) % 360).withSaturation(0.62).withLightness(0.70).toColor();
      final accentSeed = ranked.length > 2
          ? ranked[(index + 2) % ranked.length]
          : hsl.withHue((hsl.hue + 158 + index * 13) % 360).withSaturation(0.58).withLightness(0.42).toColor();
      final primary = ServiceThemeFactory.ensureContrast(seed, Colors.white);
      final secondary = ServiceThemeFactory.ensureContrast(
        secondarySeed,
        const Color(0xFF0D1B2A),
      );
      final accent = ServiceThemeFactory.ensureContrast(accentSeed, Colors.white);
      suggestions.add(ServicePaletteSuggestion(
        primary: primary,
        secondary: secondary,
        accent: accent,
        label: 'اقتراح ${index + 1}',
      ));
    }
    return suggestions;
  }

  static const warmNavySuggestion = ServicePaletteSuggestion(
    primary: Color(0xFF00236F),
    secondary: Color(0xFFB8860B),
    accent: Color(0xFF0F766E),
    label: 'ألوان Warm Navy الافتراضية',
    isDefault: true,
  );
}

class _ColorBin {
  int red = 0;
  int green = 0;
  int blue = 0;
  int count = 0;
  int get chroma {
    final r = red ~/ count;
    final g = green ~/ count;
    final b = blue ~/ count;
    final max = [r, g, b].reduce((a, b) => a > b ? a : b);
    final min = [r, g, b].reduce((a, b) => a < b ? a : b);
    return max - min;
  }
}
