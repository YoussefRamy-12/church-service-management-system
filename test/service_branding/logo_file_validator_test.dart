import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/service/domain/exceptions/service_branding_exception.dart';
import 'package:church_service_management_system/features/service/domain/validators/logo_file_validator.dart';

void main() {
  test('accepts PNG, JPG/JPEG and WebP signatures', () {
    expect(
      LogoFileValidator.validate(
        fileName: 'logo.png',
        bytes: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      ),
      'image/png',
    );
    expect(
      LogoFileValidator.validate(
        fileName: 'logo.jpg',
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0x00]),
      ),
      'image/jpeg',
    );
    expect(
      LogoFileValidator.validate(
        fileName: 'logo.jpeg',
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0x00]),
      ),
      'image/jpeg',
    );
    expect(
      LogoFileValidator.validate(
        fileName: 'logo.webp',
        bytes: Uint8List.fromList([
          0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00,
          0x57, 0x45, 0x42, 0x50,
        ]),
      ),
      'image/webp',
    );
  });

  test('rejects unsupported extensions and mismatched image content', () {
    expect(
      () => LogoFileValidator.validate(
        fileName: 'logo.gif',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
      throwsA(isA<ServiceBrandingValidationException>()),
    );
    expect(
      () => LogoFileValidator.validate(
        fileName: 'logo.png',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
      throwsA(isA<ServiceBrandingValidationException>()),
    );
  });

  test('rejects files larger than 2 MB before upload', () {
    expect(
      () => LogoFileValidator.validate(
        fileName: 'large.png',
        bytes: Uint8List(LogoFileValidator.maxBytes + 1),
      ),
      throwsA(isA<ServiceBrandingValidationException>()),
    );
  });
}
