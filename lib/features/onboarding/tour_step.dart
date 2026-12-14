import 'package:flutter/material.dart';

/// A single, role-specific onboarding stop.
class TourStep {
  const TourStep({
    required this.id,
    required this.targetKey,
    required this.title,
    required this.description,
  });

  final String id;
  final GlobalKey targetKey;
  final String title;
  final String description;
}
