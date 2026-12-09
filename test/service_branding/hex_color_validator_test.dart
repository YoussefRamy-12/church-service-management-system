import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/service/domain/validators/hex_color_validator.dart';

void main() {
  group('HexColorValidator', () {
    test('accepts six-digit HEX colors', () {
      expect(HexColorValidator.isValid('#000000'), isTrue);
      expect(HexColorValidator.isValid('#aBcD09'), isTrue);
    });

    test('rejects values outside #RRGGBB', () {
      for (final value in [
        '000000',
        '#FFF',
        '#GGGGGG',
        '#12345678',
        ' #123456',
        '#12345 ',
      ]) {
        expect(HexColorValidator.isValid(value), isFalse, reason: value);
      }
    });

    test('normalizes valid colors to uppercase before persistence', () {
      expect(HexColorValidator.normalizeOptional('#12abEf'), '#12ABEF');
      expect(HexColorValidator.normalizeOptional(null), isNull);
      expect(() => HexColorValidator.normalizeOptional('bad'), throwsFormatException);
    });

    test('optional validation accepts null only as the optional value', () {
      expect(HexColorValidator.isValidOptional(null), isTrue);
      expect(HexColorValidator.isValidOptional('#12ABef'), isTrue);
      expect(HexColorValidator.isValidOptional('invalid'), isFalse);
    });
  });
}
