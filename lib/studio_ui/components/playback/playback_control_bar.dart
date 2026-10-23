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
    final colors = context.studioColors;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Left: Present & Blank Buttons
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: onPresent,
              icon: Icon(
                Icons.play_arrow_rounded,
                size: 16,
                color: colors.lime,
              ),
              label: Text(
                'Present',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: colors.lime,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.deepGreen,
                side: BorderSide(
                  color: colors.lime.withValues(alpha: 0.4),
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
                    ? colors.emergencyRed.withValues(alpha: 0.2)
                    : colors.card,
                side: BorderSide(
                  color: isBlanked
                      ? colors.emergencyRed
                      : colors.borderLight,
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
                          ? colors.emergencyRed
                          : colors.textSecondary,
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
                          ? colors.emergencyRed
                          : colors.textPrimary,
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
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: colors.textPrimary,
              ),
              style: IconButton.styleFrom(
                backgroundColor: colors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: BorderSide(color: colors.borderLight),
                ),
                padding: const EdgeInsets.all(4),
              ),
              tooltip: 'Previous Slide (←)',
            ),
            const SizedBox(width: 10),
            Text(
              'Slide ${currentSlideIndex + 1} of $totalSlides',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              onPressed: onStepNext,
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textPrimary,
              ),
              style: IconButton.styleFrom(
                backgroundColor: colors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: BorderSide(color: colors.borderLight),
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
            Icon(Icons.circle, size: 6, color: colors.lime),
            const SizedBox(width: 6),
            Text(
              resolutionText,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
