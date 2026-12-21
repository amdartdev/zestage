import 'package:cue_editor/cue_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/verse_annotation.dart';

/// Maps Zestage's active [StudioPalette] into a self-contained [CueEditorTheme]
/// so `packages/cue_editor` stays zero-coupled to Zestage's theme layer.
CueEditorTheme cueEditorThemeFromStudio(BuildContext context) {
  final palette = context.studioPalette;
  return CueEditorTheme(
    surface: palette.panel,
    subPanel: palette.subPanel,
    card: palette.card,
    cardHover: palette.cardHover,
    border: palette.border,
    borderActive: palette.borderActive,
    textPrimary: palette.textPrimary,
    textSecondary: palette.textSecondary,
    textMuted: palette.textMuted,
    accent: palette.accent,
    accentSoft: palette.accentSoft,
    accentBorder: palette.accentBorder,
    preview: palette.telemetry,
    previewSoft: palette.telemetrySoft,
    live: palette.live,
    liveSoft: palette.liveSoft,
    liveSoftText: palette.liveSoftText,
    highlightGoldArgb: StudioColors.highlightGoldArgb,
    textGoldArgb: StudioColors.textGoldArgb,
    textCyanArgb: StudioColors.textCyanArgb,
    cardRadius: StudioRadii.lg,
    controlRadius: StudioRadii.sm,
    spacingSm: StudioSpacing.sm,
    spacingMd: StudioSpacing.md,
  );
}

CueEmphasis emphasisToCueEmphasis(EmphasisType type) => switch (type) {
  EmphasisType.bold => CueEmphasis.bold,
  EmphasisType.italic => CueEmphasis.italic,
  EmphasisType.underline => CueEmphasis.underline,
  EmphasisType.strikethrough => CueEmphasis.strikethrough,
  EmphasisType.markerHighlight => CueEmphasis.markerHighlight,
  EmphasisType.textColor => CueEmphasis.textColor,
  EmphasisType.spotlightDim => CueEmphasis.spotlightDim,
};

EmphasisType cueEmphasisToEmphasis(CueEmphasis type) => switch (type) {
  CueEmphasis.bold => EmphasisType.bold,
  CueEmphasis.italic => EmphasisType.italic,
  CueEmphasis.underline => EmphasisType.underline,
  CueEmphasis.strikethrough => EmphasisType.strikethrough,
  CueEmphasis.markerHighlight => EmphasisType.markerHighlight,
  CueEmphasis.textColor => EmphasisType.textColor,
  CueEmphasis.spotlightDim => EmphasisType.spotlightDim,
};

List<CueTextSpan> verseAnnotationsToCueSpans(
  List<VerseAnnotation> annotations,
) {
  return [
    for (final a in annotations)
      if (a.isValid)
        CueTextSpan(
          id: a.id,
          start: a.startOffset,
          end: a.endOffset,
          emphases: a.types.map(emphasisToCueEmphasis).toSet(),
          foregroundColorArgb: a.customTextColorArgb,
          highlightColorArgb: a.customHighlightColorArgb,
          createdAt: a.createdAt,
        ),
  ];
}

List<VerseAnnotation> cueSpansToVerseAnnotations(List<CueTextSpan> spans) {
  return [
    for (final s in spans)
      if (s.isValid)
        VerseAnnotation(
          id: s.id,
          startOffset: s.start,
          endOffset: s.end,
          types: s.emphases.map(cueEmphasisToEmphasis).toSet(),
          customTextColorArgb: s.foregroundColorArgb,
          customHighlightColorArgb: s.highlightColorArgb,
          createdAt: s.createdAt ?? DateTime.now(),
        ),
  ];
}

/// Converts a Zestage [PlaylistItem] into a portable [CueDocument].
///
/// Bible items are marked `readOnly: true` so text mutations are guarded by
/// Zestage's reusable `StudioOperationAlertDialog` while live selection
/// highlighting remains immediately available.
CueDocument playlistItemToCueDocument(PlaylistItem item) {
  final isBible = item.category == SlideCategory.bible;
  return CueDocument(
    id: item.id,
    title: item.title,
    blocks: [
      for (var i = 0; i < item.slides.length; i++)
        () {
          final slide = item.slides[i];
          final label = slide.category == SlideCategory.song
              ? SongVerseItem.resolveCueLabel(
                  stanzaTag: slide.stanzaTag,
                  header: slide.header,
                  slideIndex: i,
                )
              : (slide.stanzaTag ?? slide.header);
          return CueBlock(
            id: slide.id,
            label: label,
            text: slide.category == SlideCategory.song
                ? ChordParser.stripChords(slide.body)
                : slide.body,
            spans: verseAnnotationsToCueSpans(slide.annotations),
            readOnly: isBible,
            metadata: {
              'category': slide.category.name,
              if (slide.footer.isNotEmpty) 'footer': slide.footer,
              if (slide.verseNumber != null) 'verseNumber': slide.verseNumber,
            },
          );
        }(),
    ],
  );
}

/// Applies text and span edits from [block] back onto [slide].
ProjectionSlide applyCueBlockToSlide(ProjectionSlide slide, CueBlock block) {
  return slide.copyWith(
    body: block.text,
    annotations: cueSpansToVerseAnnotations(block.spans),
  );
}
