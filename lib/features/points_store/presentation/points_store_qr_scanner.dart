import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

typedef PointsStoreQrScannerBuilder = Widget Function({
  required ValueChanged<String> onCode,
  Key? key,
});

class PointsStoreQrScanner extends StatefulWidget {
  const PointsStoreQrScanner({
    super.key,
    required this.onCode,
  });

  final ValueChanged<String> onCode;

  @override
  State<PointsStoreQrScanner> createState() => _PointsStoreQrScannerState();
}

class _PointsStoreQrScannerState extends State<PointsStoreQrScanner>
    with WidgetsBindingObserver {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _handlingCode = false;
  bool _closing = false;
  bool _disposed = false;
  String? _cameraError;
  Future<void>? _startOperation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closing || _disposed || _handlingCode) return;
    if (state == AppLifecycleState.resumed) {
      _startCamera();
    } else {
      _pauseCamera();
    }
  }

  Future<void> _startCamera() {
    if (!mounted || _closing || _disposed || _handlingCode) {
      return Future<void>.value();
    }
    final current = _startOperation;
    if (current != null) return current;
    final operation = _startCameraInternal();
    _startOperation = operation;
    return operation.whenComplete(() {
      if (identical(_startOperation, operation)) _startOperation = null;
    });
  }

  Future<void> _startCameraInternal() async {
    try {
      await _controller.start();
      final lifecycleState = WidgetsBinding.instance.lifecycleState;
      if (!mounted ||
          _closing ||
          _disposed ||
          _handlingCode ||
          (lifecycleState != null &&
              lifecycleState != AppLifecycleState.resumed)) {
        await _stopCamera();
        return;
      }
      setState(() => _cameraError = null);
    } catch (error) {
      _showCameraError(error);
    }
  }

  String _localizeCameraError(Object error) {
    final raw = error.toString().toLowerCase();
    final permissionDenied =
        (error is MobileScannerException &&
            error.errorCode == MobileScannerErrorCode.permissionDenied) ||
        raw.contains('permission');
    final noCamera =
        (error is MobileScannerException &&
            error.errorCode == MobileScannerErrorCode.unsupported) ||
        raw.contains('no camera') ||
        raw.contains('camera not found') ||
        raw.contains('no cameras') ||
        raw.contains('unsupported') ||
        raw.contains('not available');
    if (permissionDenied) {
      return 'يلزم السماح بالوصول إلى الكاميرا لمسح بطاقة التلميذ.';
    }
    if (noCamera) {
      return 'لا توجد كاميرا متاحة على هذا الجهاز أو أن الكاميرا غير مدعومة.';
    }
    return 'تعذر تشغيل الكاميرا. تحقق من أذونات الكاميرا وحاول مرة أخرى.';
  }

  void _showCameraError(Object error) {
    if (!mounted || _closing || _disposed) return;
    final message = _localizeCameraError(error);
    if (_cameraError == message) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _closing || _disposed || _cameraError == message) return;
      setState(() => _cameraError = message);
    });
  }

  Future<void> _requestPermission() async {
    try {
      final settings = Uri.parse('app-settings:');
      if (await canLaunchUrl(settings)) {
        await launchUrl(settings);
        return;
      }
    } catch (_) {
      // Fall through to a normal camera retry.
    }
    await _startCamera();
  }

  Future<void> _pauseCamera() async {
    final inFlight = _startOperation;
    if (inFlight != null) {
      try {
        await inFlight.timeout(const Duration(milliseconds: 150));
      } catch (_) {}
    }
    await _stopCamera();
  }

  Future<void> _stopCamera() async {
    try {
      await _controller.stop();
    } catch (_) {
      // Camera may already be stopped or unavailable.
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handlingCode || _closing || _disposed) return;
    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');
    if (value.isEmpty) return;

    _handlingCode = true;
    await _stopCamera();
    if (!mounted || _closing) return;
    widget.onCode(value.trim());
  }

  Future<void> _toggleTorch() async {
    if (_closing || _disposed || _cameraError != null) return;
    try {
      await _controller.toggleTorch();
    } catch (_) {
      // Torch is optional and may disappear with the active camera.
    }
  }

  @override
  void dispose() {
    _closing = true;
    WidgetsBinding.instance.removeObserver(this);
    if (!_disposed) {
      _disposed = true;
      unawaited(_disposeController());
    }
    super.dispose();
  }

  Future<void> _disposeController() async {
    final inFlight = _startOperation;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {}
    }
    await _stopCamera();
    try {
      await _controller.dispose();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_cameraError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_off_outlined, size: 52, color: scheme.error),
              const SizedBox(height: 12),
              Text(_cameraError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _cameraError!.contains('السماح')
                    ? _requestPermission
                    : _startCamera,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            fit: BoxFit.cover,
            errorBuilder: (context, error) {
              _showCameraError(error);
              return Center(
                child: Text(
                  _localizeCameraError(error),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error),
                ),
              );
            },
          ),
        ),
        IgnorePointer(
          child: Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: scheme.primary, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          top: 12,
          end: 12,
          child: ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) {
              final available = state.torchState != TorchState.unavailable;
              if (!available) return const SizedBox.shrink();
              final enabled = state.torchState == TorchState.on;
              return IconButton.filledTonal(
                onPressed: _toggleTorch,
                tooltip: enabled ? 'إطفاء الكشاف' : 'تشغيل الكشاف',
                icon: Icon(
                  enabled ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
