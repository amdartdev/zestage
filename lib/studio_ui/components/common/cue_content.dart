import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/verse_annotation.dart';

TextSpan cueTextSpan(
  ProjectionSlide slide, {
  required Color ink,
  required double fontSize,
  FontWeight weight = FontWeight.normal,
}) {
  final clean = slide.category == SlideCategory.song
      ? ChordParser.stripChords(slide.body)
      : slide.body;
  final segments = sliceTextWithAnnotations(clean, slide.annotations);
  return TextSpan(
    children: [
      for (final segment in segments)
        TextSpan(
          text: segment.text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: segment.isBold ? FontWeight.bold : weight,
            fontStyle: segment.isItalic ? FontStyle.italic : FontStyle.normal,
            color: (segment.foregroundColor ?? ink).withValues(
              alpha: segment.isDimmedBySpotlight ? 0.35 : 1,
            ),
            backgroundColor: segment.isHighlighted
                ? segment.highlightColor ??
                      const Color(StudioColors.highlightGoldArgb)
                          .withValues(alpha: 0.35)
                : null,
            decoration: TextDecoration.combine([
              if (segment.isUnderlined) TextDecoration.underline,
              if (segment.isStrikethrough) TextDecoration.lineThrough,
            ]),
          ),
        ),
    ],
  );
}

class CueChordPills extends StatelessWidget {
  const CueChordPills({super.key, required this.slide});
  final ProjectionSlide slide;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    if (!slide.showChords) return const SizedBox.shrink();
    final chords = ChordParser.parseLine(
      slide.body,
      transposeSemitones: slide.chordTransposeSemitones,
    ).map((part) => part.chord).whereType<String>();
    return Wrap(
      spacing: StudioSpacing.xs,
      runSpacing: StudioSpacing.xs,
      children: [
        for (final chord in chords)
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(StudioRadii.xs),
              color: palette.accentSoft,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: StudioSpacing.xs),
              child: Text(
                chord,
                style: StudioTypography.telemetry.copyWith(
                  color: palette.accent,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
