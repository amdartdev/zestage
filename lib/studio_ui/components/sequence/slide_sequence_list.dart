import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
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
          child: Wrap(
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
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
