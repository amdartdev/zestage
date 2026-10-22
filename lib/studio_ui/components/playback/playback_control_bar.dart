import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Transport strip located under the preview canvas for real-time presentation control.
class PlaybackControlBar extends StatelessWidget {
  final int currentSlideIndex;
  final int totalSlides;
  final bool isBlanked;
  final VoidCallback onPresent;
  final VoidCallback onToggleBlank;
  final VoidCallback onStepPrevious;
  final VoidCallback onStepNext;
  final String resolutionText;

  const PlaybackControlBar({
    super.key,
    required this.currentSlideIndex,
    required this.totalSlides,
    required this.isBlanked,
    required this.onPresent,
    required this.onToggleBlank,
    required this.onStepPrevious,
    required this.onStepNext,
    this.resolutionText = '1920 × 1080',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Left: Present & Blank Buttons
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: onPresent,
              icon: const Icon(
                Icons.play_arrow_rounded,
                size: 16,
                color: StudioColors.lime,
              ),
              label: const Text(
                'Present',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: StudioColors.lime,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: StudioColors.deepGreen,
                side: BorderSide(
                  color: StudioColors.lime.withValues(alpha: 0.4),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: onToggleBlank,
              style: OutlinedButton.styleFrom(
                backgroundColor: isBlanked
                    ? StudioColors.emergencyRed.withValues(alpha: 0.2)
                    : StudioColors.card,
                side: BorderSide(
                  color: isBlanked
                      ? StudioColors.emergencyRed
                      : StudioColors.borderLight,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isBlanked
                          ? StudioColors.emergencyRed
                          : StudioColors.textSecondary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Blank',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isBlanked
                          ? StudioColors.emergencyRed
                          : StudioColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Center: Stepper Controls
        Row(
          children: [
            IconButton(
              onPressed: onStepPrevious,
              icon: const Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: Colors.white,
              ),
              style: IconButton.styleFrom(
                backgroundColor: StudioColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: const BorderSide(color: StudioColors.borderLight),
                ),
                padding: const EdgeInsets.all(4),
              ),
              tooltip: 'Previous Slide (←)',
            ),
            const SizedBox(width: 10),
            Text(
              'Slide ${currentSlideIndex + 1} of $totalSlides',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: StudioColors.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              onPressed: onStepNext,
              icon: const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white,
              ),
              style: IconButton.styleFrom(
                backgroundColor: StudioColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: const BorderSide(color: StudioColors.borderLight),
                ),
                padding: const EdgeInsets.all(4),
              ),
              tooltip: 'Next Slide (→)',
            ),
          ],
        ),

        // Right: Resolution Indicator
        Row(
          children: [
            const Icon(Icons.circle, size: 6, color: StudioColors.lime),
            const SizedBox(width: 6),
            Text(
              resolutionText,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: StudioColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
