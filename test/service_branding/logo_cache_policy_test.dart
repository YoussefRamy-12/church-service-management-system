import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/service/data/logo_cache_policy.dart';

void main() {
  group('LogoCachePolicy', () {
    test('same object path with a newer version refreshes cached bytes', () {
      expect(
        LogoCachePolicy.shouldRefresh(
          remoteLogoPath: 'service-1/logo.png',
          remoteLogoVersion: 200,
          cachedLogoPath: 'service-1/logo.png',
          cachedLogoVersion: 100,
        ),
        isTrue,
      );
    });

    test('same path and version reuses the cached bytes', () {
      expect(
        LogoCachePolicy.shouldRefresh(
          remoteLogoPath: 'service-1/logo.png',
          remoteLogoVersion: 200,
          cachedLogoPath: 'service-1/logo.png',
          cachedLogoVersion: 200,
        ),
        isFalse,
      );
    });
  });
}
