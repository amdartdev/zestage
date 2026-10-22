import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import 'keyboard_shortcut_tag.dart';

enum StudioButtonVariant {
  primary,
  secondary,
  ghost,
  danger,
}

/// Standard tactile studio button adhering strictly to the Sanctuary Live Deck
/// color palette and border radii.
class StudioButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final StudioButtonVariant variant;
  final VoidCallback? onPressed;
  final String? shortcutHint;
  final bool dense;
  final String? tooltip;

  const StudioButton({
    super.key,
    this.label,
    this.icon,
    this.variant = StudioButtonVariant.secondary,
    this.onPressed,
    this.shortcutHint,
    this.dense = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Border? border;

    switch (variant) {
      case StudioButtonVariant.primary:
        bg = StudioColors.lime;
        fg = StudioColors.limeDark;
        border = null;
        break;
      case StudioButtonVariant.secondary:
        bg = StudioColors.card;
        fg = StudioColors.textPrimary;
        border = Border.all(color: StudioColors.borderLight);
        break;
      case StudioButtonVariant.ghost:
        bg = Colors.transparent;
        fg = StudioColors.textSecondary;
        border = null;
        break;
      case StudioButtonVariant.danger:
        bg = StudioColors.emergencyRed;
        fg = Colors.white;
        border = null;
        break;
    }

    final verticalPad = dense ? 5.0 : 8.0;
    final horizontalPad = dense ? 10.0 : 14.0;

    Widget content = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        hoverColor: variant == StudioButtonVariant.ghost
            ? StudioColors.cardHover
            : null,
        child: Ink(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: border,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPad,
            vertical: verticalPad,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: dense ? 14 : 16, color: fg),
                if (label != null) SizedBox(width: dense ? 5 : 8),
              ],
              if (label != null)
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: dense ? 11.5 : 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              if (shortcutHint != null) ...[
                const SizedBox(width: 8),
                KeyboardShortcutTag(shortcutHint!),
              ],
            ],
          ),
        ),
      ),
    );

    if (tooltip != null) {
      content = Tooltip(message: tooltip!, child: content);
    }

    return content;
  }
}
