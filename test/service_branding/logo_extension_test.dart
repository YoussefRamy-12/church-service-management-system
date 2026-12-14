import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/service/data/supabase_service_repository.dart';

void main() {
  group('SupabaseServiceRepository.logoExtensionForMimeType', () {
    test('maps supported MIME types to Storage policy extensions', () {
      expect(SupabaseServiceRepository.logoExtensionForMimeType('image/png'), 'png');
      expect(SupabaseServiceRepository.logoExtensionForMimeType('image/jpeg'), 'jpg');
      expect(SupabaseServiceRepository.logoExtensionForMimeType('image/webp'), 'webp');
    });

    test('never emits jpeg and rejects unsupported MIME types', () {
      expect(
        () => SupabaseServiceRepository.logoExtensionForMimeType('image/gif'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
