class LinkedStudentSensitiveMergeResult {
  const LinkedStudentSensitiveMergeResult({
    required this.created,
    required this.filledColumns,
    required this.skippedColumns,
  });

  final bool created;
  final List<String> filledColumns;
  final List<String> skippedColumns;
}

class LinkedStudentSensitiveMergeException implements Exception {
  const LinkedStudentSensitiveMergeException(
    this.arabicMessage, {
    this.cause,
    this.stackTrace,
  });

  final String arabicMessage;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() => arabicMessage;
}
