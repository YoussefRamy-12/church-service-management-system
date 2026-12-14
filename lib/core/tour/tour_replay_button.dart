import 'package:flutter/material.dart';

/// An [IconButton] displaying `"؟"` that replays the current screen's tour.
class TourReplayButton extends StatelessWidget {
  const TourReplayButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'إعادة شرح الشاشة',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: const Text(
        '؟',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
