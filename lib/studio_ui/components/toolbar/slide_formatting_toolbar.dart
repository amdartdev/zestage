import 'package:material_ui/material_ui.dart';
import '../../../core/fonts/font_manager.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';

/// Rich-text formatting bar connected to [SlideFormattingController].
/// Uses a responsive [Wrap] layout and fine-grained listeners to prevent UI jank.
class SlideFormattingToolbar extends StatelessWidget {
  final SlideFormattingController controller;
  final VoidCallback? onResetSlideFormatting;
  final void Function(VerseAnnotation annotation)? onAnnotationCreated;
  final void Function(List<VerseAnnotation> annotations)? onAnnotationsUpdated;
  final VoidCallback? onClearSelectionFormatting;
  final String? boldShortcutHint;
  final String? italicShortcutHint;
  final String? underlineShortcutHint;

  const SlideFormattingToolbar({
    super.key,
    required this.controller,
    this.onResetSlideFormatting,
    this.onAnnotationCreated,
    this.onAnnotationsUpdated,
    this.onClearSelectionFormatting,
    this.boldShortcutHint,
    this.italicShortcutHint,
    this.underlineShortcutHint,
  });

  static String _withHint(String base, String? hint) {
    if (hint != null && hint.isNotEmpty) {
      return '$base ($hint)';
    }
    return base;
  }

  void _applyEmphasis(EmphasisType type) {
    if (!controller.hasActiveSelection) return;
    final updatedList = controller.toggleEmphasisForSelection(type);
    if (updatedList != null) {
      onAnnotationsUpdated?.call(updatedList);
      final target = updatedList.firstWhere(
        (a) =>
            a.startOffset <= controller.selectionStart &&
            a.endOffset >= controller.selectionEnd,
        orElse: () => VerseAnnotation(
          id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
          startOffset: controller.selectionStart,
          endOffset: controller.selectionEnd,
          types: controller.activeSelectionEmphasisTypes,
          createdAt: DateTime.now(),
        ),
      );
      onAnnotationCreated?.call(target);
    }
  }

  void _applyHighlightColor(int argb) {
    if (!controller.hasActiveSelection) return;
    final updatedList = controller.setHighlightColorForSelection(argb);
    if (updatedList != null) {
      onAnnotationsUpdated?.call(updatedList);
      final target = updatedList.firstWhere(
        (a) =>
            a.startOffset <= controller.selectionStart &&
            a.endOffset >= controller.selectionEnd,
        orElse: () => VerseAnnotation(
          id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
          startOffset: controller.selectionStart,
          endOffset: controller.selectionEnd,
          types: controller.activeSelectionEmphasisTypes,
          customHighlightColorArgb: argb,
          createdAt: DateTime.now(),
        ),
      );
      onAnnotationCreated?.call(target);
    }
  }

  void _applyTextColor(int argb) {
    if (!controller.hasActiveSelection) return;
    final updatedList = controller.setTextColorForSelection(argb);
    if (updatedList != null) {
      onAnnotationsUpdated?.call(updatedList);
      final target = updatedList.firstWhere(
        (a) =>
            a.startOffset <= controller.selectionStart &&
            a.endOffset >= controller.selectionEnd,
        orElse: () => VerseAnnotation(
          id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
          startOffset: controller.selectionStart,
          endOffset: controller.selectionEnd,
          types: controller.activeSelectionEmphasisTypes,
          customTextColorArgb: argb,
          createdAt: DateTime.now(),
        ),
      );
      onAnnotationCreated?.call(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasSelection = controller.hasActiveSelection;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.panel,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasSelection
                  ? colors.lime.withValues(alpha: 0.6)
                  : colors.borderLight,
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.start,
            runAlignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Font Family Dropdown
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _resolveActiveFont(controller.fontFamily),
                  dropdownColor: colors.card,
                  menuMaxHeight: 380,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: Icon(
                    Icons.keyboard_arrow_down,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                  items: _buildFontDropdownItems(controller.fontFamily),
                  onChanged: (val) {
                    if (val != null) controller.setFontFamily(val);
                  },
                ),
              ),
              const SizedBox(width: 8),

              // Font Size Dropdown
              DropdownButtonHideUnderline(
                child: DropdownButton<double>(
                  value: controller.fontSize,
                  dropdownColor: colors.card,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: Icon(
                    Icons.keyboard_arrow_down,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                  items: const [
                    DropdownMenuItem(value: 20.0, child: Text('20px')),
                    DropdownMenuItem(value: 24.0, child: Text('24px')),
                    DropdownMenuItem(value: 28.0, child: Text('28px')),
                    DropdownMenuItem(value: 32.0, child: Text('32px')),
                    DropdownMenuItem(value: 36.0, child: Text('36px')),
                    DropdownMenuItem(value: 44.0, child: Text('44px')),
                    DropdownMenuItem(value: 48.0, child: Text('48px')),
                  ],
                  onChanged: (val) {
                    if (val != null) controller.setFontSize(val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              _buildDivider(colors),
              const SizedBox(width: 8),

              // Style Buttons: Bold, Italic, Strikethrough, Underline
              _StyleButton(
                label: 'B',
                isBold: true,
                isActive: controller.isSelectionBold,
                tooltip: _withHint(
                  hasSelection ? 'Bold (Selection)' : 'Bold (Entire Slide)',
                  boldShortcutHint,
                ),
                onTap: () {
                  if (hasSelection) {
                    _applyEmphasis(EmphasisType.bold);
                  } else {
                    controller.toggleBold();
                  }
                },
              ),
              const SizedBox(width: 3),
              _StyleButton(
                label: 'I',
                isItalic: true,
                isActive: controller.isSelectionItalic,
                tooltip: _withHint(
                  hasSelection ? 'Italic (Selection)' : 'Italic (Entire Slide)',
                  italicShortcutHint,
                ),
                onTap: () {
                  if (hasSelection) {
                    _applyEmphasis(EmphasisType.italic);
                  } else {
                    controller.toggleItalic();
                  }
                },
              ),
              const SizedBox(width: 3),
              _StyleButton(
                label: 'S',
                isStrikethrough: true,
                isActive: controller.isSelectionStrikethrough,
                tooltip: hasSelection
                    ? 'Strikethrough (Selection)'
                    : 'Strikethrough (Entire Slide)',
                onTap: () {
                  if (hasSelection) {
                    _applyEmphasis(EmphasisType.strikethrough);
                  } else {
                    controller.toggleStrikethrough();
                  }
                },
              ),
              const SizedBox(width: 3),
              _StyleButton(
                label: 'U',
                isUnderlined: true,
                isActive: controller.isSelectionUnderline,
                tooltip: _withHint(
                  'Underline (Selection)',
                  underlineShortcutHint,
                ),
                onTap: () {
                  if (hasSelection) {
                    _applyEmphasis(EmphasisType.underline);
                  }
                },
              ),
              const SizedBox(width: 6),

              // Marker Highlight Picker
              _buildMarkerPicker(context, colors, hasSelection),
              const SizedBox(width: 3),

              // Text Color Picker
              _buildColorPicker(context, colors, hasSelection),
              const SizedBox(width: 8),
              _buildDivider(colors),
              const SizedBox(width: 8),

              // Alignment Buttons
              _AlignmentButton(
                icon: Icons.format_align_left_rounded,
                isActive: controller.textAlign == TextAlign.left,
                onTap: () => controller.setTextAlign(TextAlign.left),
              ),
              const SizedBox(width: 3),
              _AlignmentButton(
                icon: Icons.format_align_center_rounded,
                isActive: controller.textAlign == TextAlign.center,
                onTap: () => controller.setTextAlign(TextAlign.center),
              ),
              const SizedBox(width: 3),
              _AlignmentButton(
                icon: Icons.format_align_right_rounded,
                isActive: controller.textAlign == TextAlign.right,
                onTap: () => controller.setTextAlign(TextAlign.right),
              ),
              const SizedBox(width: 12),

              // Reset / Clear formatting button
              TextButton.icon(
                onPressed: hasSelection
                    ? () {
                        if (onClearSelectionFormatting != null) {
                          onClearSelectionFormatting!();
                        } else {
                          final updated =
                              controller.clearSelectionFormatting();
                          if (updated != null) {
                            onAnnotationsUpdated?.call(updated);
                          }
                        }
                      }
                    : onResetSlideFormatting,
                icon: Icon(
                  hasSelection
                      ? Icons.format_clear_rounded
                      : Icons.refresh_rounded,
                  size: 13,
                  color: hasSelection
                      ? colors.emergencyRed
                      : colors.textSecondary,
                ),
                label: Text(
                  hasSelection ? 'Clear Sel' : 'Reset',
                  style: TextStyle(
                    fontSize: 11,
                    color: hasSelection
                        ? colors.emergencyRed
                        : colors.textSecondary,
                  ),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDivider(StudioPalette colors) {
    return Container(
      width: 1,
      height: 18,
      color: colors.borderLight,
    );
  }

  static List<DropdownMenuItem<String>> _buildFontDropdownItems(
    String activeFamily,
  ) {
    final available = FontManager().availableFonts;
    final items = available.map((f) {
      return DropdownMenuItem<String>(
        value: f.family,
        child: SizedBox(
          width: 155,
          child: Text(
            f.displayName,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: f.family),
          ),
        ),
      );
    }).toList();

    final matches = available.where(
      (f) => f.family.toLowerCase() == activeFamily.toLowerCase(),
    );
    if (matches.isEmpty) {
      items.insert(
        0,
        DropdownMenuItem<String>(
          value: activeFamily,
          child: SizedBox(
            width: 155,
            child: Text(activeFamily, overflow: TextOverflow.ellipsis),
          ),
        ),
      );
    }
    return items;
  }

  static String _resolveActiveFont(String current) {
    final available = FontManager().availableFonts;
    final match = available.where(
      (f) => f.family.toLowerCase() == current.toLowerCase(),
    );
    if (match.isNotEmpty) return match.first.family;
    return current;
  }

  Widget _buildMarkerPicker(BuildContext context, StudioPalette colors, bool hasSelection) {
    return PopupMenuButton<int>(
      tooltip: hasSelection ? 'Highlight Marker (Selection)' : 'Highlight Marker',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.borderLight),
      ),
      color: colors.card,
      itemBuilder: (context) => [
        const PopupMenuItem<int>(
          value: StudioColors.highlightGoldArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFF59E0B), size: 14),
              SizedBox(width: 8),
              Text('Gold Amber', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem<int>(
          value: StudioColors.highlightLimeArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: colors.lime, size: 14),
              const SizedBox(width: 8),
              const Text('Electric Lime', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const PopupMenuItem<int>(
          value: StudioColors.highlightBlueArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFF0284C7), size: 14),
              SizedBox(width: 8),
              Text('Cyan Blue', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
      onSelected: (argb) {
        if (hasSelection) {
          _applyHighlightColor(argb);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.borderLight),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.highlight_rounded, size: 14, color: colors.accentAmber),
            const SizedBox(width: 3),
            Icon(Icons.arrow_drop_down, size: 12, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPicker(BuildContext context, StudioPalette colors, bool hasSelection) {
    return PopupMenuButton<int>(
      tooltip: hasSelection ? 'Text Color (Selection)' : 'Text Color',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.borderLight),
      ),
      color: colors.card,
      itemBuilder: (context) => [
        const PopupMenuItem<int>(
          value: StudioColors.textGoldArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFFDE047), size: 14),
              SizedBox(width: 8),
              Text('Gold Yellow', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem<int>(
          value: StudioColors.textLimeArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: colors.lime, size: 14),
              const SizedBox(width: 8),
              const Text('Lime Green', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const PopupMenuItem<int>(
          value: StudioColors.textCyanArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFF38BDF8), size: 14),
              SizedBox(width: 8),
              Text('Sky Cyan', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const PopupMenuItem<int>(
          value: StudioColors.textCoralArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFFB7185), size: 14),
              SizedBox(width: 8),
              Text('Coral Rose', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
      onSelected: (argb) {
        if (hasSelection) {
          _applyTextColor(argb);
        } else {
          controller.setCustomTextColor(Color(argb));
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.borderLight),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.format_color_text_rounded, size: 14, color: colors.lime),
            const SizedBox(width: 3),
            Icon(Icons.arrow_drop_down, size: 12, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _StyleButton extends StatelessWidget {
  final String label;
  final bool isBold;
  final bool isItalic;
  final bool isStrikethrough;
  final bool isUnderlined;
  final bool isActive;
  final String tooltip;
  final VoidCallback onTap;

  const _StyleButton({
    required this.label,
    this.isBold = false,
    this.isItalic = false,
    this.isStrikethrough = false,
    this.isUnderlined = false,
    required this.isActive,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: isActive ? colors.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isActive ? colors.lime : Colors.transparent,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
                decoration: isStrikethrough
                    ? TextDecoration.lineThrough
                    : (isUnderlined ? TextDecoration.underline : TextDecoration.none),
                color: isActive ? colors.lime : colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AlignmentButton extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _AlignmentButton({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: isActive ? colors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive ? colors.lime : Colors.transparent,
          ),
        ),
        child: Center(
          child: Icon(
            icon,
            size: 14,
            color: isActive ? colors.lime : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
