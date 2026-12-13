import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/service_branding_providers.dart';

/// Generic service logo presentation. It reads bytes through the repository,
/// which transparently serves the Drift cache when the app is offline.
class ServiceLogo extends ConsumerWidget {
  const ServiceLogo({
    super.key,
    required this.serviceId,
    required this.serviceName,
    required this.logoPath,
    this.logoVersion,
    required this.size,
    this.fallback,
    this.previewBytes,
  });

  final String serviceId;
  final String serviceName;
  final String? logoPath;
  final int? logoVersion;
  final double size;
  final Widget? fallback;
  final Uint8List? previewBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final initial = serviceName.trim().isEmpty
        ? '؟'
        : String.fromCharCode(serviceName.trim().runes.first);
    final fallbackWidget = fallback ??
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              initial,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        );

    Widget imageOrFallback(Uint8List? bytes) {
      if (bytes == null || bytes.isEmpty) return fallbackWidget;
      return Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallbackWidget,
      );
    }

    final Widget content;
    if (previewBytes != null) {
      content = imageOrFallback(previewBytes);
    } else if (logoPath == null || logoPath!.isEmpty) {
      content = fallbackWidget;
    } else {
      final logo = ref.watch(
        serviceLogoBytesProvider((serviceId, logoPath!, logoVersion)),
      );
      content = logo.when(
        data: imageOrFallback,
        loading: () => Center(
          child: SizedBox(
            width: size * 0.28,
            height: size * 0.28,
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (error, stackTrace) => fallbackWidget,
      );
    }

    return Semantics(
      identifier: 'service-logo-$serviceId',
      label: 'شعار $serviceName',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipOval(child: content),
      ),
    );
  }
}
