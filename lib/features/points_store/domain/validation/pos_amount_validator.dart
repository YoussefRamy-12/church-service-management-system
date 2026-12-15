class PosAmountValidator {
  const PosAmountValidator._();

  static const int maxSpendAmount = 1000;

  static String normalizeDigits(String value) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternArabicIndic = '۰۱۲۳۴۵۶۷۸۹';
    final result = StringBuffer();
    for (final rune in value.runes) {
      final character = String.fromCharCode(rune);
      final arabicIndex = arabicIndic.indexOf(character);
      final easternIndex = easternArabicIndic.indexOf(character);
      if (arabicIndex >= 0) {
        result.write(arabicIndex);
      } else if (easternIndex >= 0) {
        result.write(easternIndex);
      } else {
        result.write(character);
      }
    }
    return result.toString();
  }

  static int? parse(String value) {
    final normalized = normalizeDigits(value).trim();
    if (normalized.isEmpty || !RegExp(r'^\d+$').hasMatch(normalized)) {
      return null;
    }
    return int.tryParse(normalized);
  }

  static bool isValid(String value) {
    final amount = parse(value);
    return amount != null && amount >= 1 && amount <= maxSpendAmount;
  }
}
