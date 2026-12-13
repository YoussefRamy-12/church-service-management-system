import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/service_branding_provider.dart';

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
    this.fallback = const SizedBox.shrink(),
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
    Widget imageOrFallback(Uint8List? bytes) {
      if (bytes == null || bytes.isEmpty) return fallback;
      final imageSize = size > 44 ? 44.0 : size;
      return Semantics(
        identifier: 'service-logo-$serviceId',
        label: 'شعار $serviceName',
        image: true,
        child: SizedBox(
          width: imageSize,
          height: imageSize,
          child: ClipOval(
            child: Image.memory(
              bytes,
              width: imageSize,
              height: imageSize,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
          ),
        ),
      );
    }

    if (previewBytes != null) return imageOrFallback(previewBytes);
    if (logoPath == null || logoPath!.isEmpty) return fallback;

    final logo = ref.watch(
      serviceLogoBytesProvider((serviceId, logoPath!, logoVersion)),
    );
    return logo.when(
      data: imageOrFallback,
      loading: () => fallback,
      error: (error, stackTrace) => fallback,
    );
  }
}
