import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import 'keyboard_shortcut_tag.dart';

enum StudioButtonVariant { primary, secondary, ghost, selected, danger }

/// Shared action button for studio controls and navigation.
class StudioButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final StudioButtonVariant variant;
  final VoidCallback? onPressed;
  final String? shortcutHint;
  final bool dense;
  final bool pill;
  final String? tooltip;
  final bool leading;
  final Alignment alignment;

  const StudioButton({
    super.key,
    this.label,
    this.icon,
    this.variant = StudioButtonVariant.secondary,
    this.onPressed,
    this.shortcutHint,
    this.dense = false,
    this.pill = false,
    this.tooltip,
    this.leading = false,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    Color bg;
    Color fg;
    BorderSide? border;

    switch (variant) {
      case StudioButtonVariant.primary:
        bg = colors.accent;
        fg = colors.onAccent;
        border = null;
        break;
      case StudioButtonVariant.secondary:
        bg = colors.card;
        fg = colors.textPrimary;
        border = BorderSide(color: colors.border);
        break;
      case StudioButtonVariant.ghost:
        bg = Colors.transparent;
        fg = colors.textSecondary;
        border = null;
        break;
      case StudioButtonVariant.selected:
        bg = colors.accentSoft;
        fg = colors.accent;
        border = BorderSide(color: colors.accentBorder);
        break;
      case StudioButtonVariant.danger:
        bg = colors.liveControl;
        fg = colors.onLive;
        border = null;
        break;
    }

    final verticalPad = dense ? 5.0 : 8.0;
    final horizontalPad = dense ? 10.0 : 14.0;

    Widget content = TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        alignment: alignment,
        minimumSize: WidgetStatePropertyAll(Size(0, dense ? 28 : 36)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: horizontalPad,
            vertical: verticalPad,
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return colors.subPanel;
          if (states.contains(WidgetState.hovered)) {
            if (variant == StudioButtonVariant.primary) return colors.limeHover;
            if (variant != StudioButtonVariant.danger) return colors.cardHover;
          }
          return bg;
        }),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? colors.textMuted : fg,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: colors.telemetry, width: 2)
              : border ?? BorderSide.none,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              pill ? StudioRadii.pill : StudioRadii.sm,
            ),
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          const TextStyle(
            fontFamily: 'Geist',
            fontFamilyFallback: ['Segoe UI'],
          ).copyWith(fontSize: dense ? 11.5 : 13, fontWeight: FontWeight.w600),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: leading
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 14 : 16),
            if (label != null) SizedBox(width: dense ? 5 : 8),
          ],
          if (label != null)
            Flexible(child: Text(label!, overflow: TextOverflow.ellipsis)),
          if (shortcutHint != null) ...[
            const SizedBox(width: StudioSpacing.sm),
            KeyboardShortcutTag(shortcutHint!),
          ],
        ],
      ),
    );

    if (tooltip != null) {
      content = Tooltip(message: tooltip!, child: content);
    }

    return content;
  }
}
