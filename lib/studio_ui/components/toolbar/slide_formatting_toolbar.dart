import 'package:flutter/material.dart';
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

  const SlideFormattingToolbar({
    super.key,
    required this.controller,
    this.onResetSlideFormatting,
    this.onAnnotationCreated,
    this.onAnnotationsUpdated,
    this.onClearSelectionFormatting,
  });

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
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasSelection = controller.hasActiveSelection;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF121923),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasSelection
                  ? StudioColors.lime.withValues(alpha: 0.6)
                  : StudioColors.borderLight,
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
                  value: controller.fontFamily,
                  dropdownColor: StudioColors.card,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 14,
                    color: StudioColors.textSecondary,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Cormorant Garamond',
                      child: Text('Cormorant Garamond (Serif)'),
                    ),
                    DropdownMenuItem(
                      value: 'Inter',
                      child: Text('Inter (Sans)'),
                    ),
                    DropdownMenuItem(
                      value: 'Space Grotesk',
                      child: Text('Space Grotesk'),
                    ),
                    DropdownMenuItem(
                      value: 'JetBrains Mono',
                      child: Text('JetBrains Mono'),
                    ),
                  ],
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
                  dropdownColor: StudioColors.card,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 14,
                    color: StudioColors.textSecondary,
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
              _buildDivider(),
              const SizedBox(width: 8),

              // Style Buttons: Bold, Italic, Strikethrough, Underline
              _StyleButton(
                label: 'B',
                isBold: true,
                isActive: controller.isSelectionBold,
                tooltip: hasSelection ? 'Bold (Selection)' : 'Bold (Entire Slide)',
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
                tooltip: hasSelection ? 'Italic (Selection)' : 'Italic (Entire Slide)',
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
                tooltip: 'Underline (Selection)',
                onTap: () {
                  if (hasSelection) {
                    _applyEmphasis(EmphasisType.underline);
                  }
                },
              ),
              const SizedBox(width: 6),

              // Marker Highlight Picker
              _buildMarkerPicker(context, hasSelection),
              const SizedBox(width: 3),

              // Text Color Picker
              _buildColorPicker(context, hasSelection),
              const SizedBox(width: 8),
              _buildDivider(),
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
                      ? StudioColors.emergencyRed
                      : StudioColors.textSecondary,
                ),
                label: Text(
                  hasSelection ? 'Clear Sel' : 'Reset',
                  style: TextStyle(
                    fontSize: 11,
                    color: hasSelection
                        ? StudioColors.emergencyRed
                        : StudioColors.textSecondary,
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

  Widget _buildDivider() {
    return Container(
      width: 1,
      height: 18,
      color: StudioColors.borderLight,
    );
  }

  Widget _buildMarkerPicker(BuildContext context, bool hasSelection) {
    return PopupMenuButton<int>(
      tooltip: hasSelection ? 'Highlight Marker (Selection)' : 'Highlight Marker',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: StudioColors.borderLight),
      ),
      color: StudioColors.card,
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
        const PopupMenuItem<int>(
          value: StudioColors.highlightLimeArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: StudioColors.lime, size: 14),
              SizedBox(width: 8),
              Text('Electric Lime', style: TextStyle(fontSize: 12)),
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
          color: StudioColors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioColors.borderLight),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.highlight_rounded, size: 14, color: StudioColors.accentAmber),
            SizedBox(width: 3),
            Icon(Icons.arrow_drop_down, size: 12, color: StudioColors.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPicker(BuildContext context, bool hasSelection) {
    return PopupMenuButton<int>(
      tooltip: hasSelection ? 'Text Color (Selection)' : 'Text Color',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: StudioColors.borderLight),
      ),
      color: StudioColors.card,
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
        const PopupMenuItem<int>(
          value: StudioColors.textLimeArgb,
          child: Row(
            children: [
              Icon(Icons.circle, color: StudioColors.lime, size: 14),
              SizedBox(width: 8),
              Text('Lime Green', style: TextStyle(fontSize: 12)),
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
          color: StudioColors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioColors.borderLight),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.format_color_text_rounded, size: 14, color: StudioColors.lime),
            SizedBox(width: 3),
            Icon(Icons.arrow_drop_down, size: 12, color: StudioColors.textSecondary),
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
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: isActive ? StudioColors.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isActive ? StudioColors.lime : Colors.transparent,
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
                color: isActive ? StudioColors.lime : StudioColors.textSecondary,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: isActive ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive ? StudioColors.lime : Colors.transparent,
          ),
        ),
        child: Center(
          child: Icon(
            icon,
            size: 14,
            color: isActive ? StudioColors.lime : StudioColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
