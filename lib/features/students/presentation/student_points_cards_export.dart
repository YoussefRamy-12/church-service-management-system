import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef StudentPointsCardsExportCallback = Future<void> Function({
  required BuildContext context,
  required String serviceId,
  String? classId,
  String? className,
  List<String>? studentIds,
  required bool singleStudent,
});

final studentPointsCardsExportCallbackProvider =
    Provider<StudentPointsCardsExportCallback?>((ref) => null);
