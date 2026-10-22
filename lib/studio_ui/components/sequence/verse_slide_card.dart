import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';

/// Interactive slide card representing an individual verse or chorus.
/// Uses in-place [SelectableText.rich] for non-destructive character-level selection.
class VerseSlideCard extends StatelessWidget {
  final ProjectionSlide slide;
  final int slideIndex;
  final bool isSelectedInPreview;
  final bool isLiveOnAir;
  final SlideFormattingController controller;
  final VoidCallback onCue;

  const VerseSlideCard({
    super.key,
    required this.slide,
    required this.slideIndex,
    required this.isSelectedInPreview,
    this.isLiveOnAir = false,
    required this.controller,
    required this.onCue,
  });

  @override
  Widget build(BuildContext context) {
    final cleanLyrics = ChordParser.stripChords(slide.body);
    final verseSegments = sliceTextWithAnnotations(cleanLyrics, slide.annotations);
    final slideNumber = (slideIndex + 1).toString().padLeft(2, '0');

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasActiveSelectionOnThisSlide =
            controller.selectionSlideId == slide.id && controller.hasActiveSelection;

        return InkWell(
          onTap: onCue,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSelectedInPreview
                  ? StudioColors.card
                  : const Color(0xFF111822),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: hasActiveSelectionOnThisSlide
                    ? StudioColors.accentAmber
                    : (isSelectedInPreview
                        ? StudioColors.borderActive
                        : StudioColors.borderLight),
                width: hasActiveSelectionOnThisSlide ? 1.5 : 1,
              ),
              boxShadow: isSelectedInPreview
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row: Slide #, Tag, Selection Indicator, and Cue button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          slideNumber,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: StudioColors.textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E2837),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            (slide.stanzaTag ?? slide.header).toUpperCase(),
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: StudioColors.textSecondary,
                            ),
                          ),
                        ),
                        if (hasActiveSelectionOnThisSlide) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: StudioColors.deepGreen,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: StudioColors.lime.withValues(alpha: 0.6),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.format_paint,
                                  size: 10,
                                  color: StudioColors.lime,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'Selecting',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: StudioColors.lime,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),

                    // Preview / Cue State
                    if (isSelectedInPreview)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: StudioColors.deepGreenBorder,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: StudioColors.lime.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Text(
                              'In preview',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: StudioColors.lime,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.play_arrow,
                              size: 12,
                              color: StudioColors.lime,
                            ),
                          ],
                        ),
                      )
                    else
                      InkWell(
                        onTap: onCue,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: StudioColors.card,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: StudioColors.borderLight,
                            ),
                          ),
                          child: const Row(
                            children: [
                              Text(
                                'Cue',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: StudioColors.textSecondary,
                                ),
                              ),
                              SizedBox(width: 3),
                              Icon(
                                Icons.arrow_forward,
                                size: 10,
                                color: StudioColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),

                // Selectable lyrics body
                SelectableText.rich(
                  TextSpan(
                    children: verseSegments.map((seg) {
                      return TextSpan(
                        text: seg.text,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: seg.isBold
                              ? FontWeight.bold
                              : (isSelectedInPreview
                                  ? FontWeight.w600
                                  : FontWeight.w400),
                          fontStyle: seg.isItalic
                              ? FontStyle.italic
                              : FontStyle.normal,
                          decoration: TextDecoration.combine([
                            if (seg.isUnderlined) TextDecoration.underline,
                            if (seg.isStrikethrough) TextDecoration.lineThrough,
                          ]),
                          color: seg.foregroundColor ??
                              (isSelectedInPreview
                                  ? Colors.white
                                  : const Color(0xFFCBD5E1)),
                          backgroundColor: seg.isHighlighted
                              ? (seg.highlightColor ??
                                  const Color(StudioColors.highlightGoldArgb)
                                      .withValues(alpha: 0.35))
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  cursorColor: StudioColors.lime,
                  showCursor: false,
                  style: const TextStyle(height: 1.4),
                  onSelectionChanged: (selection, cause) {
                    if (selection.isValid &&
                        !selection.isCollapsed &&
                        selection.start != selection.end) {
                      controller.setSelection(
                        selection: selection,
                        slideId: slide.id,
                        slideIndex: slideIndex,
                        rawSlideBody: slide.body,
                        annotations: slide.annotations,
                      );
                    } else if (controller.selectionSlideId == slide.id) {
                      controller.clearSelection();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
