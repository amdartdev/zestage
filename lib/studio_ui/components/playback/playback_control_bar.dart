import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';

/// Tactile playback actions card for presentation trigger, blackout blank,
/// clear formatting, and slide stepper navigation.
class PlaybackControlBar extends StatelessWidget {
  final int currentSlideIndex;
  final int totalSlides;
  final bool isBlanked;
  final VoidCallback onPresent;
  final VoidCallback onToggleBlank;
  final VoidCallback onStepPrevious;
  final VoidCallback onStepNext;
  final VoidCallback? onClear;
  final String resolutionText;
  final String? presentShortcutHint;
  final String? blankShortcutHint;
  final String? clearShortcutHint;

  const PlaybackControlBar({
    super.key,
    required this.currentSlideIndex,
    required this.totalSlides,
    required this.isBlanked,
    required this.onPresent,
    required this.onToggleBlank,
    required this.onStepPrevious,
    required this.onStepNext,
    this.onClear,
    this.resolutionText = '1920 × 1080',
    this.presentShortcutHint,
    this.blankShortcutHint,
    this.clearShortcutHint,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final hasSlides = totalSlides > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderLight),
        boxShadow: [
          BoxShadow(
            color: colors.isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Row: Present, Blank, and Clear action buttons
          Row(
            children: [
              // Present Live Trigger
              Expanded(
                flex: 4,
                child: Tooltip(
                  message: presentShortcutHint != null && presentShortcutHint!.isNotEmpty
                      ? 'Present Live ($presentShortcutHint)'
                      : 'Present Live',
                  child: ElevatedButton.icon(
                  onPressed: hasSlides ? onPresent : null,
                  icon: Icon(
                    Icons.play_arrow_rounded,
                    size: 15,
                    color: hasSlides ? colors.lime : colors.textMuted,
                  ),
                  label: Text(
                    'Present',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: hasSlides ? colors.lime : colors.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.deepGreen,
                    disabledBackgroundColor: colors.subPanel,
                    side: BorderSide(
                      color: hasSlides
                          ? colors.lime.withValues(alpha: 0.4)
                          : colors.borderLight,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                ),
                ),
              ),
              const SizedBox(width: 6),

              // Blank Screen Output Toggle
              Expanded(
                flex: 3,
                child: Tooltip(
                  message: blankShortcutHint != null && blankShortcutHint!.isNotEmpty
                      ? 'Blackout Screen ($blankShortcutHint)'
                      : 'Blackout Screen',
                  child: OutlinedButton(
                  onPressed: onToggleBlank,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isBlanked
                        ? colors.emergencyRed.withValues(alpha: 0.2)
                        : (colors.isDark ? colors.subPanel : Colors.white),
                    side: BorderSide(
                      color: isBlanked
                          ? colors.emergencyRed
                          : colors.borderLight,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isBlanked
                              ? colors.emergencyRed
                              : colors.textPrimary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Blank',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isBlanked
                              ? colors.emergencyRed
                              : colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              ),
              const SizedBox(width: 6),

              // Clear Annotations / Output Text
              Expanded(
                flex: 3,
                child: Tooltip(
                  message: clearShortcutHint != null && clearShortcutHint!.isNotEmpty
                      ? 'Clear Text / Formatting ($clearShortcutHint)'
                      : 'Clear Text / Formatting',
                  child: OutlinedButton(
                  onPressed: onClear,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.isDark
                        ? colors.subPanel
                        : Colors.white,
                    side: BorderSide(color: colors.borderLight),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 1,
            color: colors.borderLight.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 6),

          // Bottom Row: Stepper Controls (Slide X of Y, Previous / Next chevron triggers)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                hasSlides
                    ? 'Slide ${currentSlideIndex + 1} of $totalSlides'
                    : 'No slides cued',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: hasSlides ? colors.textPrimary : colors.textSecondary,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: hasSlides ? onStepPrevious : null,
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: hasSlides ? colors.textPrimary : colors.textMuted,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: colors.subPanel,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(color: colors.borderLight),
                      ),
                      padding: const EdgeInsets.all(4),
                      minimumSize: const Size(28, 28),
                    ),
                    tooltip: 'Previous Slide (←)',
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: hasSlides ? onStepNext : null,
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: hasSlides ? colors.textPrimary : colors.textMuted,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: colors.subPanel,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(color: colors.borderLight),
                      ),
                      padding: const EdgeInsets.all(4),
                      minimumSize: const Size(28, 28),
                    ),
                    tooltip: 'Next Slide (→)',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
