import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Predefined color swatch palette for text foreground and marker highlights.
class ColorSwatchPopover extends StatelessWidget {
  final Color? selectedColor;
  final ValueChanged<Color?> onColorSelected;
  final bool isHighlightMode;

  const ColorSwatchPopover({
    super.key,
    required this.selectedColor,
    required this.onColorSelected,
    this.isHighlightMode = false,
  });

  static const List<NamedColor> textPresets = [
    NamedColor('Gold', Color(0xFFFDE047)),
    NamedColor('Lime', Color(0xFF4BE277)),
    NamedColor('Cyan', Color(0xFF38BDF8)),
    NamedColor('Coral', Color(0xFFFB7185)),
    NamedColor('White', Color(0xFFFFFFFF)),
  ];

  static const List<NamedColor> highlightPresets = [
    NamedColor('Gold Marker', Color(0xFFF59E0B)),
    NamedColor('Lime Marker', Color(0xFF4BE277)),
    NamedColor('Cyan Marker', Color(0xFF0284C7)),
    NamedColor('Emerald Marker', Color(0xFF059669)),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final presets = isHighlightMode ? highlightPresets : textPresets;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.elevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.borderLight),
        boxShadow: [
          BoxShadow(
            color: colors.isDark ? Colors.black45 : Colors.black12,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isHighlightMode ? 'Marker Highlight' : 'Text Color',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.textSecondary,
                  letterSpacing: 0.4,
                ),
              ),
              InkWell(
                onTap: () => onColorSelected(null),
                child: Text(
                  'Clear',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.textMuted,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: presets.map((preset) {
              final isSelected = selectedColor?.toARGB32() == preset.color.toARGB32();
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: preset.name,
                  child: InkWell(
                    onTap: () => onColorSelected(preset.color),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: preset.color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.25),
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check,
                              size: 13,
                              color: Colors.black87,
                            )
                          : null,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class NamedColor {
  final String name;
  final Color color;

  const NamedColor(this.name, this.color);
}
