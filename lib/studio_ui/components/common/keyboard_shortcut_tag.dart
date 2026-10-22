import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Clean monospace keycap tag for displaying keyboard shortcuts (e.g., ⌘K, Space).
class KeyboardShortcutTag extends StatelessWidget {
  final String shortcut;

  const KeyboardShortcutTag(this.shortcut, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: StudioColors.elevated,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: StudioColors.borderLight, width: 1),
      ),
      child: Text(
        shortcut,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: StudioColors.textSecondary,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
