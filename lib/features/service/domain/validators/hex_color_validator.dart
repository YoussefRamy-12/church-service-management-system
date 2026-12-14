/// Validation helpers for six-digit CSS/Material HEX colors.
abstract final class HexColorValidator {
  static final RegExp _hexColorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

  static bool isValid(String value) => _hexColorPattern.hasMatch(value);

  /// Null is a valid optional color; non-null values must be #RRGGBB.
  static bool isValidOptional(String? value) =>
      value == null || isValid(value);

  /// Returns a canonical uppercase #RRGGBB value after validation.
  static String? normalizeOptional(String? value) {
    if (!isValidOptional(value)) {
      throw const FormatException('Color must use the #RRGGBB HEX format.');
    }
    return value?.toUpperCase();
  }
}
