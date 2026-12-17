import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../common/cue_content.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';

/// Interactive slide card representing an individual verse or chorus.
/// Uses in-place [SelectableText.rich] for non-destructive character-level selection.
class VerseSlideCard extends StatelessWidget {
  final ProjectionSlide slide;
  final int slideIndex;
  final bool isSelectedInPreview;
  final bool isLiveOnAir;
  final SlideFormattingController controller;
  final VoidCallback onCue;
  final bool compact;
  final TextAlign textAlign;
  final double textScale;
  final ValueChanged<List<VerseAnnotation>>? onAnnotationsUpdated;

  const VerseSlideCard({
    super.key,
    required this.slide,
    required this.slideIndex,
    required this.isSelectedInPreview,
    this.isLiveOnAir = false,
    required this.controller,
    required this.onCue,
    this.compact = false,
    this.textAlign = TextAlign.left,
    this.textScale = 1,
    this.onAnnotationsUpdated,
  });

  @override
  Widget build(BuildContext context) {
    final slideNumber = (slideIndex + 1).toString().padLeft(2, '0');
    final colors = context.studioColors;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasActiveSelectionOnThisSlide =
            controller.selectionSlideId == slide.id &&
            controller.hasActiveSelection;

        final tone = isLiveOnAir
            ? StudioCardTone.live
            : hasActiveSelectionOnThisSlide
            ? StudioCardTone.accent
            : isSelectedInPreview
            ? StudioCardTone.selected
            : StudioCardTone.normal;

        return StudioCard(
          tone: tone,
          radius: StudioRadii.lg,
          padding: EdgeInsets.all(
            compact ? StudioSpacing.sm : StudioSpacing.md,
          ),
          onTap: onCue,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: Slide #, Tag, Selection Indicator, and Cue button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: StudioSpacing.sm,
                      runSpacing: StudioSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          slideNumber,
                          style: StudioTypography.telemetry.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isLiveOnAir
                                ? colors.liveSoftText
                                : colors.textMuted,
                          ),
                        ),
                        StudioStatusBadge(
                          label: slide.category == SlideCategory.song
                              ? SongVerseItem.resolveCueLabel(
                                  stanzaTag: slide.stanzaTag,
                                  header: slide.header,
                                  slideIndex: slideIndex,
                                )
                              : (slide.stanzaTag ?? slide.header),
                          status: isLiveOnAir
                              ? StudioBadgeStatus.live
                              : StudioBadgeStatus.neutral,
                        ),
                        if (hasActiveSelectionOnThisSlide)
                          const StudioStatusBadge(
                            label: 'Selecting',
                            status: StudioBadgeStatus.accent,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: StudioSpacing.sm),
                  if (isLiveOnAir)
                    const StudioStatusBadge(
                      label: 'On Air',
                      status: StudioBadgeStatus.live,
                      showDot: true,
                    )
                  else if (isSelectedInPreview)
                    const StudioStatusBadge(
                      label: 'In preview',
                      status: StudioBadgeStatus.preview,
                    )
                  else
                    StudioButton(
                      label: 'Cue',
                      icon: Icons.arrow_forward,
                      dense: true,
                      variant: StudioButtonVariant.secondary,
                      onPressed: onCue,
                    ),
                ],
              ),
              const SizedBox(height: 6),

              // Selectable lyrics body
              CueChordPills(slide: slide),
              SelectableText.rich(
                cueTextSpan(
                  slide,
                  ink: isSelectedInPreview || isLiveOnAir
                      ? colors.textPrimary
                      : colors.textSecondary,
                  fontSize: 13 * textScale,
                  weight: isSelectedInPreview || isLiveOnAir
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
                textAlign: textAlign,
                cursorColor: colors.telemetry,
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
              if (hasActiveSelectionOnThisSlide &&
                  onAnnotationsUpdated != null)
                _CueEmphasis(
                  controller: controller,
                  slide: slide,
                  onChanged: onAnnotationsUpdated!,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CueEmphasis extends StatelessWidget {
  const _CueEmphasis({
    required this.controller,
    required this.slide,
    required this.onChanged,
  });
  final SlideFormattingController controller;
  final ProjectionSlide slide;
  final ValueChanged<List<VerseAnnotation>> onChanged;

  void _apply(List<VerseAnnotation>? annotations) {
    if (annotations != null) onChanged(annotations);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Wrap(
          spacing: StudioSpacing.xs,
          runSpacing: StudioSpacing.xs,
          children: [
            StudioButton(
              label: 'Gold Marker',
              shortcutHint: '1',
              dense: true,
              onPressed: () => _apply(
                controller.setHighlightColorForSelection(
                  StudioColors.highlightGoldArgb,
                ),
              ),
            ),
            StudioButton(
              label: 'Gold Text',
              shortcutHint: '2',
              dense: true,
              onPressed: () => _apply(
                controller.setTextColorForSelection(StudioColors.textGoldArgb),
              ),
            ),
            StudioButton(
              label: 'Cyan Text',
              shortcutHint: '3',
              dense: true,
              onPressed: () => _apply(
                controller.setTextColorForSelection(StudioColors.textCyanArgb),
              ),
            ),
            StudioButton(
              label: 'Spotlight Dim',
              shortcutHint: '4',
              dense: true,
              onPressed: () => _apply(
                controller.toggleEmphasisForSelection(
                  EmphasisType.spotlightDim,
                ),
              ),
            ),
            for (final (label, type) in const [
              ('B', EmphasisType.bold),
              ('I', EmphasisType.italic),
              ('U', EmphasisType.underline),
            ])
              StudioButton(
                label: label,
                dense: true,
                onPressed: () =>
                    _apply(controller.toggleEmphasisForSelection(type)),
              ),
            StudioButton(
              label: 'Clear All',
              shortcutHint: 'Esc',
              dense: true,
              onPressed: slide.annotations.isEmpty
                  ? null
                  : () => onChanged(const []),
            ),
          ],
        ),
        Wrap(
          spacing: StudioSpacing.xs,
          children: [
            for (final annotation in slide.annotations)
              InputChip(
                label: Text(
                  annotation.types.map((type) => type.name).join(' · '),
                ),
                onDeleted: () => onChanged(
                  slide.annotations
                      .where((item) => item.id != annotation.id)
                      .toList(),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
