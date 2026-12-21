import 'package:material_ui/material_ui.dart';

import 'cue_editor_theme.dart';

enum CueSurfaceTone { normal, preview, live, focused }

/// Standardized interactive block surface card shared across `cue_editor`.
class CueSurfaceCard extends StatelessWidget {
  const CueSurfaceCard({
    super.key,
    required this.theme,
    required this.child,
    this.tone = CueSurfaceTone.normal,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
    this.onDoubleTap,
  });

  final CueEditorTheme theme;
  final Widget child;
  final CueSurfaceTone tone;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color border, double borderWidth) = switch (tone) {
      CueSurfaceTone.normal => (theme.card, theme.border, 1.0),
      CueSurfaceTone.preview => (theme.previewSoft, theme.preview, 1.5),
      CueSurfaceTone.live => (theme.card, theme.live, 2.0),
      CueSurfaceTone.focused => (theme.accentSoft, theme.accentBorder, 1.5),
    };

    final borderRadius = BorderRadius.circular(theme.cardRadius);
    final content = Padding(padding: padding, child: child);

    return Material(
      color: fill,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: border, width: borderWidth),
      ),
      child: onTap == null && onDoubleTap == null
          ? content
          : InkWell(
              onTap: onTap,
              onDoubleTap: onDoubleTap,
              hoverColor: theme.cardHover,
              borderRadius: borderRadius,
              child: content,
            ),
    );
  }
}

enum CuePillTone { neutral, preview, live, accent }

/// Compact status/label pill shared across toolbar and block headers.
class CueStatusPill extends StatelessWidget {
  const CueStatusPill({
    super.key,
    required this.theme,
    required this.label,
    this.tone = CuePillTone.neutral,
    this.icon,
    this.showDot = false,
  });

  final CueEditorTheme theme;
  final String label;
  final CuePillTone tone;
  final IconData? icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color border, Color fg) = switch (tone) {
      CuePillTone.neutral => (theme.subPanel, theme.border, theme.textSecondary),
      CuePillTone.preview => (theme.previewSoft, theme.preview, theme.preview),
      CuePillTone.live => (theme.liveSoft, theme.live, theme.liveSoftText),
      CuePillTone.accent => (theme.accentSoft, theme.accentBorder, theme.accent),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(theme.controlRadius),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDot) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: fg),
              ),
              const SizedBox(width: 5),
            ],
            if (icon != null) ...[
              Icon(icon, size: 11, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recessed capsule grouping related controls inside [CueEditorToolbar].
class CueToolbarGroup extends StatelessWidget {
  const CueToolbarGroup({
    super.key,
    required this.theme,
    required this.children,
  });

  final CueEditorTheme theme;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.subPanel,
        borderRadius: BorderRadius.circular(theme.controlRadius),
        border: Border.all(color: theme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Dense, non-focus-stealing toolbar/action button used in [CueEditorToolbar]
/// and [CueEditorView] so clicking formatting actions preserves text selection.
class CueToolbarButton extends StatelessWidget {
  const CueToolbarButton({
    super.key,
    required this.theme,
    required this.label,
    required this.onPressed,
    this.icon,
    this.swatchColor,
    this.shortcutHint,
    this.tooltip,
    this.active = false,
  });

  final CueEditorTheme theme;
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? swatchColor;
  final String? shortcutHint;
  final String? tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final bg = active ? theme.accentSoft : Colors.transparent;
    final border = active ? theme.accentBorder : Colors.transparent;
    final fg = !enabled
        ? theme.textMuted.withValues(alpha: 0.45)
        : active
        ? theme.accent
        : theme.textPrimary;

    Widget button = Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(theme.controlRadius - 1),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        onTap: onPressed,
        canRequestFocus: false,
        hoverColor: theme.cardHover,
        borderRadius: BorderRadius.circular(theme.controlRadius - 1),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (swatchColor != null) ...[
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: enabled
                        ? swatchColor
                        : swatchColor!.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(
                      color: theme.borderActive.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
              ],
              if (icon != null) ...[
                Icon(icon, size: 13, color: fg),
                if (label.isNotEmpty) const SizedBox(width: 4),
              ],
              if (label.isNotEmpty)
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: fg,
                  ),
                ),
              if (shortcutHint != null) ...[
                const SizedBox(width: 4),
                Text(
                  shortcutHint!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: enabled
                        ? theme.textMuted
                        : theme.textMuted.withValues(alpha: 0.35),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
