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
  final Widget fallback;
  final Uint8List? previewBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget imageOrFallback(Uint8List? bytes) {
      if (bytes == null || bytes.isEmpty) return fallback;
      return _ServiceLogoImage(
        bytes: bytes,
        serviceId: serviceId,
        serviceName: serviceName,
        size: size > 44 ? 44 : size,
        fallback: fallback,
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

class _ServiceLogoImage extends StatefulWidget {
  const _ServiceLogoImage({
    required this.bytes,
    required this.serviceId,
    required this.serviceName,
    required this.size,
    required this.fallback,
  });

  final Uint8List bytes;
  final String serviceId;
  final String serviceName;
  final double size;
  final Widget fallback;

  @override
  State<_ServiceLogoImage> createState() => _ServiceLogoImageState();
}

class _ServiceLogoImageState extends State<_ServiceLogoImage> {
  bool _decodeFailed = false;

  @override
  void didUpdateWidget(covariant _ServiceLogoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      _decodeFailed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_decodeFailed) return widget.fallback;

    return Semantics(
      identifier: 'service-logo-${widget.serviceId}',
      label: 'شعار ${widget.serviceName}',
      image: true,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: ClipOval(
          child: Image.memory(
            widget.bytes,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _decodeFailed = true);
              });
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }
}
