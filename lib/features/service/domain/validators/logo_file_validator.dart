import 'dart:typed_data';

import '../exceptions/service_branding_exception.dart';

/// Validates picked logo bytes before they are sent to Supabase Storage.
abstract final class LogoFileValidator {
  static const int maxBytes = 2 * 1024 * 1024;

  static String validate({
    required String fileName,
    required Uint8List bytes,
  }) {
    if (bytes.isEmpty) {
      throw const ServiceBrandingValidationException('الصورة المختارة فارغة.');
    }
    if (bytes.length > maxBytes) {
      throw const ServiceBrandingValidationException(
        'يجب ألا يتجاوز حجم الشعار 2 ميجابايت.',
      );
    }

    final extension = fileName.split('.').last.toLowerCase().trim();
    final mimeType = switch (extension) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => throw const ServiceBrandingValidationException(
        'اختر صورة بصيغة PNG أو JPG أو WebP فقط.',
      ),
    };

    if (!_matchesSignature(bytes, mimeType)) {
      throw const ServiceBrandingValidationException(
        'محتوى الملف لا يطابق صيغة الصورة المحددة.',
      );
    }
    return mimeType;
  }

  static bool _matchesSignature(Uint8List bytes, String mimeType) {
    switch (mimeType) {
      case 'image/png':
        return bytes.length >= 8 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47 &&
            bytes[4] == 0x0D &&
            bytes[5] == 0x0A &&
            bytes[6] == 0x1A &&
            bytes[7] == 0x0A;
      case 'image/jpeg':
        return bytes.length >= 3 &&
            bytes[0] == 0xFF &&
            bytes[1] == 0xD8 &&
            bytes[2] == 0xFF;
      case 'image/webp':
        return bytes.length >= 12 &&
            bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46 &&
            bytes[8] == 0x57 &&
            bytes[9] == 0x45 &&
            bytes[10] == 0x42 &&
            bytes[11] == 0x50;
      default:
        return false;
    }
  }
}
