import 'package:flutter/material.dart';
import '../../broadcast/broadcast_hub.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/verse_annotation.dart';

/// Interactive live scripture/lyric transcript that lets the operator select
/// any text range and apply non-destructive emphasis (Marker Highlight,
/// Text Color, Bold/Italic/Underline, and Pastor Spotlight dimming) in real time.
class InteractiveVerseHighlighter extends StatefulWidget {
  final BroadcastHub hub;

  const InteractiveVerseHighlighter({
    super.key,
    required this.hub,
  });

  @override
  State<InteractiveVerseHighlighter> createState() =>
      _InteractiveVerseHighlighterState();
}

class _InteractiveVerseHighlighterState
    extends State<InteractiveVerseHighlighter> {
  TextSelection _currentSelection = const TextSelection.collapsed(offset: -1);

  bool get _hasActiveSelection =>
      _currentSelection.isValid && !_currentSelection.isCollapsed;

  void _applyFormatting({
    required Set<EmphasisType> types,
    int? textColorArgb,
    int? highlightColorArgb,
  }) {
    if (!_hasActiveSelection) return;
    final start = _currentSelection.start;
    final end = _currentSelection.end;
    if (start < 0 || end <= start) return;

    widget.hub.addOrUpdateAnnotation(
      VerseAnnotation(
        id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
        startOffset: start,
        endOffset: end,
        types: types,
        customTextColorArgb: textColorArgb,
        customHighlightColorArgb: highlightColorArgb,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slide = widget.hub.liveSlide;
    final cleanText = ChordParser.stripChords(slide.body);
    final segments = sliceTextWithAnnotations(cleanText, slide.annotations);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StudioColors.cardSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _hasActiveSelection
              ? StudioColors.accentAmber
              : StudioColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header & status badge
          Row(
            children: [
              const Icon(
                Icons.auto_fix_high_rounded,
                size: 15,
                color: StudioColors.accentAmber,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'LIVE SCRIPTURE EMPHASIS (SELECT TEXT BELOW)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ),
              if (slide.annotations.isNotEmpty)
                TextButton.icon(
                  onPressed: widget.hub.clearAnnotations,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    foregroundColor: StudioColors.liveProgramRed,
                  ),
                  icon: const Icon(Icons.layers_clear_rounded, size: 14),
                  label: const Text(
                    'Clear All',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Quick Format Action Toolbar
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _FormatChip(
                label: 'Gold Marker',
                icon: Icons.border_color_rounded,
                accentColor: const Color(0xFFF59E0B),
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(
                  types: {EmphasisType.markerHighlight, EmphasisType.bold},
                  highlightColorArgb: StudioColors.highlightGoldArgb,
                ),
              ),
              _FormatChip(
                label: 'Blue Marker',
                icon: Icons.border_color_rounded,
                accentColor: const Color(0xFF38BDF8),
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(
                  types: {EmphasisType.markerHighlight, EmphasisType.bold},
                  highlightColorArgb: StudioColors.highlightBlueArgb,
                ),
              ),
              _FormatChip(
                label: 'Gold Text',
                icon: Icons.format_color_text_rounded,
                accentColor: const Color(0xFFFDE047),
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(
                  types: {EmphasisType.textColor, EmphasisType.bold},
                  textColorArgb: StudioColors.textGoldArgb,
                ),
              ),
              _FormatChip(
                label: 'Cyan Text',
                icon: Icons.format_color_text_rounded,
                accentColor: const Color(0xFF38BDF8),
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(
                  types: {EmphasisType.textColor},
                  textColorArgb: StudioColors.textCyanArgb,
                ),
              ),
              _FormatChip(
                label: 'Italic',
                icon: Icons.format_italic_rounded,
                accentColor: StudioColors.textPrimary,
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(types: {EmphasisType.italic}),
              ),
              _FormatChip(
                label: 'Underline',
                icon: Icons.format_underlined_rounded,
                accentColor: StudioColors.textPrimary,
                enabled: _hasActiveSelection,
                onTap: () => _applyFormatting(types: {EmphasisType.underline}),
              ),
              _FormatChip(
                label: 'Spotlight',
                icon: Icons.highlight_rounded,
                accentColor: StudioColors.previewGreen,
                enabled:
                    _hasActiveSelection || slide.annotations.isNotEmpty,
                onTap: () {
                  if (_hasActiveSelection) {
                    _applyFormatting(
                      types: {
                        EmphasisType.textColor,
                        EmphasisType.bold,
                        EmphasisType.spotlightDim,
                      },
                      textColorArgb: StudioColors.textGoldArgb,
                    );
                  } else {
                    widget.hub.toggleSpotlightOnActiveAnnotations();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Selectable Rich Verse Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: StudioColors.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: StudioColors.borderSubtle),
            ),
            child: SelectableText.rich(
              TextSpan(
                children: segments.map((seg) {
                  final fg = seg.foregroundColor ?? StudioColors.textPrimary;
                  return TextSpan(
                    text: seg.text,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: seg.isDimmedBySpotlight
                          ? fg.withValues(alpha: 0.38)
                          : fg,
                      backgroundColor: seg.isHighlighted
                          ? seg.highlightColor?.withValues(alpha: 0.45)
                          : null,
                      fontWeight:
                          seg.isBold ? FontWeight.w700 : FontWeight.w400,
                      fontStyle:
                          seg.isItalic ? FontStyle.italic : FontStyle.normal,
                      decoration: seg.isUnderlined
                          ? TextDecoration.underline
                          : TextDecoration.none,
                    ),
                  );
                }).toList(),
              ),
              onSelectionChanged: (selection, cause) {
                setState(() {
                  _currentSelection = selection;
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accentColor;
  final bool enabled;
  final VoidCallback onTap;

  const _FormatChip({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(5),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: enabled ? 1.0 : 0.42,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: StudioColors.elevatedSurface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: enabled
                  ? accentColor.withValues(alpha: 0.55)
                  : StudioColors.borderSubtle,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: accentColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: StudioColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
