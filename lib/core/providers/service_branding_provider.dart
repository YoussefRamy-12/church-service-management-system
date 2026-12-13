import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ServiceThemeBranding = ({
  String serviceId,
  String name,
  String? logoPath,
  int? logoVersion,
  String? primaryColor,
  String? secondaryColor,
  String? accentColor,
});

typedef ServiceDetailsUpdater = Future<void> Function({
  required String serviceId,
  required String name,
  required String churchName,
});

abstract interface class ServiceBrandingReader {
  Stream<ServiceThemeBranding?> watchBranding(String serviceId);

  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  });
}

class _UnavailableServiceBrandingReader implements ServiceBrandingReader {
  const _UnavailableServiceBrandingReader();

  @override
  Stream<ServiceThemeBranding?> watchBranding(String serviceId) async* {
    yield null;
  }

  @override
  Future<Uint8List> readLogoBytes({
    required String serviceId,
    required String logoPath,
    required int? logoVersion,
  }) async => Uint8List(0);
}

final serviceBrandingReaderProvider = Provider<ServiceBrandingReader>(
  (ref) => const _UnavailableServiceBrandingReader(),
);

final serviceThemeBrandingProvider =
    StreamProvider.family<ServiceThemeBranding?, String>((ref, serviceId) {
  return ref.watch(serviceBrandingReaderProvider).watchBranding(serviceId);
});

final serviceLogoBytesProvider = FutureProvider.family<
    Uint8List,
    (String serviceId, String logoPath, int? logoVersion)>((ref, source) {
  final (serviceId, logoPath, logoVersion) = source;
  return ref.watch(serviceBrandingReaderProvider).readLogoBytes(
        serviceId: serviceId,
        logoPath: logoPath,
        logoVersion: logoVersion,
      );
});

final serviceDetailsUpdaterProvider = Provider<ServiceDetailsUpdater>(
  (ref) => throw StateError(
    'ServiceDetailsUpdater must be wired by the app composition root.',
  ),
);
