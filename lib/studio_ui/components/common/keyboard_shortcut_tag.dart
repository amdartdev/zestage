import 'package:flutter/material.dart';
import '../../../core/shortcuts/shortcut_controller.dart';
import '../../../core/shortcuts/studio_action.dart';
import '../../../core/theme/studio_theme.dart';

/// Clean monospace keycap tag for displaying keyboard shortcuts (e.g., ⌘K, Space).
class KeyboardShortcutTag extends StatelessWidget {
  final String? shortcut;
  final StudioAction? action;
  final ShortcutController? controller;

  const KeyboardShortcutTag(
    String this.shortcut, {
    super.key,
    this.action,
    this.controller,
  });

  const KeyboardShortcutTag.forAction({
    super.key,
    required this.action,
    this.controller,
    String? fallback,
  }) : shortcut = fallback;

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    String display = shortcut ?? '';

    if (action != null && controller != null) {
      final hint = controller!.getShortcutHint(action!);
      if (hint.isNotEmpty) {
        display = hint;
      }
    }

    if (display.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: colors.elevated,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: colors.borderLight, width: 1),
      ),
      child: Text(
        display,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: colors.textSecondary,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
