import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import 'verse_slide_card.dart';

/// Central workstation list rendering the sequential slide cards for the currently selected item.
class SlideSequenceList extends StatelessWidget {
  final List<ProjectionSlide> slides;
  final int activeSlideIndex;
  final SlideFormattingController controller;
  final ValueChanged<int> onSlideSelected;

  final bool grid;
  final bool compact;
  final TextAlign textAlign;
  final double textScale;
  final String? liveSlideId;
  final ValueChanged<List<VerseAnnotation>>? onAnnotationsUpdated;
  final String? editingSlideId;
  final ValueChanged<int>? onEditSlideRequested;
  final VoidCallback? onCancelEdit;
  final void Function(int slideIndex, ProjectionSlide updatedSlide)?
  onSlideEdited;
  final String? editScopeHint;
  final ValueChanged<SlideTemplate>? onAddSlideWithTemplate;
  final bool isDeckItem;

  const SlideSequenceList({
    super.key,
    required this.slides,
    required this.activeSlideIndex,
    required this.controller,
    required this.onSlideSelected,
    this.grid = false,
    this.compact = false,
    this.textAlign = TextAlign.left,
    this.textScale = 1,
    this.liveSlideId,
    this.onAnnotationsUpdated,
    this.editingSlideId,
    this.onEditSlideRequested,
    this.onCancelEdit,
    this.onSlideEdited,
    this.editScopeHint,
    this.onAddSlideWithTemplate,
    this.isDeckItem = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    if (slides.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text(
            'No slides available for this item.',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = grid && constraints.maxWidth >= 360 ? 2 : 1;
        final cardWidth =
            (constraints.maxWidth - StudioSpacing.sm * (columns - 1)) / columns;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: StudioSpacing.sm,
                runSpacing: StudioSpacing.sm,
                children: [
                  for (var index = 0; index < slides.length; index++)
                    SizedBox(
                      width: cardWidth,
                      child: VerseSlideCard(
                        key: ValueKey(slides[index].id),
                        slide: slides[index],
                        slideIndex: index,
                        isSelectedInPreview: activeSlideIndex == index,
                        isLiveOnAir: liveSlideId == slides[index].id,
                        controller: controller,
                        onCue: () => onSlideSelected(index),
                        compact: compact,
                        textAlign: textAlign,
                        textScale: textScale,
                        onAnnotationsUpdated: onAnnotationsUpdated,
                        isEditing: editingSlideId == slides[index].id,
                        onEditRequested: onEditSlideRequested == null
                            ? null
                            : () => onEditSlideRequested!(index),
                        onCancelEdit: onCancelEdit,
                        onSlideSaved: onSlideEdited == null
                            ? null
                            : (updated) => onSlideEdited!(index, updated),
                        editScopeHint: editScopeHint,
                        isDeckSlide: isDeckItem,
                      ),
                    ),
                ],
              ),
              if (onAddSlideWithTemplate != null) ...[
                const SizedBox(height: StudioSpacing.sm),
                _AddDeckSlideCard(onSelectTemplate: onAddSlideWithTemplate!),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AddDeckSlideCard extends StatelessWidget {
  const _AddDeckSlideCard({required this.onSelectTemplate});

  final ValueChanged<SlideTemplate> onSelectTemplate;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return StudioCard(
      radius: StudioRadii.lg,
      padding: const EdgeInsets.all(StudioSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.add_box_outlined,
                size: 15,
                color: palette.accent,
              ),
              const SizedBox(width: StudioSpacing.xs),
              Text(
                'Add Slide · Choose Layout',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: StudioSpacing.sm),
          Wrap(
            spacing: StudioSpacing.xs,
            runSpacing: StudioSpacing.xs,
            children: [
              for (final template in SlideTemplate.values)
                StudioButton(
                  label: template.displayName,
                  icon: template.icon,
                  dense: true,
                  tooltip: template.description,
                  variant: StudioButtonVariant.secondary,
                  onPressed: () => onSelectTemplate(template),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
