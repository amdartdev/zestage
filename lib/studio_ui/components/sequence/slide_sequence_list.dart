import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../controllers/slide_formatting_controller.dart';
import 'verse_slide_card.dart';

/// Central workstation list rendering the sequential slide cards for the currently selected item.
class SlideSequenceList extends StatelessWidget {
  final List<ProjectionSlide> slides;
  final int activeSlideIndex;
  final SlideFormattingController controller;
  final ValueChanged<int> onSlideSelected;

  const SlideSequenceList({
    super.key,
    required this.slides,
    required this.activeSlideIndex,
    required this.controller,
    required this.onSlideSelected,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(slides.length, (idx) {
        final slide = slides[idx];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8.0),
          child: VerseSlideCard(
            slide: slide,
            slideIndex: idx,
            isSelectedInPreview: activeSlideIndex == idx,
            controller: controller,
            onCue: () => onSlideSelected(idx),
          ),
        );
      }),
    );
  }
}
